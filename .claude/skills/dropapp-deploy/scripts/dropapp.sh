#!/usr/bin/env bash
# НАВИГАЦИЯ
# Что это: исполнитель шагов скилла dropapp-deploy (см. ../SKILL.md). Каждый шаг — отдельная подкоманда,
#          чтобы Claude видел результат каждого шага и опасные шаги (wipe/apply/scale) шли через подтверждение.
# Конфиг:  .dropapp/dropapp.conf (несекретные параметры, пишет Claude на шаге 0). Секреты — только env/файлы, не печатаются.
# Состояние: .dropapp/state/ (image, build-url, rendered.yaml, validated, wipe-plan.txt, verify.txt, logs/).
# Зависимости: bash, curl, kubectl; kustomize (или kubectl kustomize) и helm — для render с --enable-helm.
#
# Подкоманды:
#   check                     окружение, kubeconfig, контекст, namespace, доступ к Jenkins
#   build                     запуск джобы Jenkins, ожидание, извлечение image -> state/image
#   render                    kustomize build --enable-helm HELM_DIR -> state/rendered.yaml
#   validate                  проверки рендера + kubectl apply --dry-run=server -> state/validated
#   plan-wipe                 список удаляемых объектов namespace -> state/wipe-plan.txt (ничего не удаляет)
#   wipe --confirm <ns>       удаление объектов из плана (только после validate того же рендера)
#   apply                     kubectl apply рендера
#   scale [replicas]          scale up целевого Deployment/StatefulSet (по умолчанию REPLICAS или 1)
#   verify                    rollout, поды, образ, события, логи, HTTP-проверка -> state/verify.txt
#   status                    быстрая диагностика namespace (только чтение)
set -euo pipefail

ROOT_DIR="${DROPAPP_HOME:-.dropapp}"
CONF="$ROOT_DIR/dropapp.conf"
STATE="$ROOT_DIR/state"
mkdir -p "$STATE"

die()  { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }
warn() { echo "WARN: $*" >&2; }

[[ -f "$CONF" ]] || die "нет $CONF — создайте его по шаблону из SKILL.md (шаг 0)"
# shellcheck disable=SC1090
source "$CONF"

: "${NAMESPACE:?NAMESPACE не задан в $CONF}"
REPLICAS="${REPLICAS:-1}"
JENKINS_TOKEN_ENV="${JENKINS_TOKEN_ENV:-JENKINS_TOKEN}"
PROTECT_KINDS="${PROTECT_KINDS:-rolebindings.rbac.authorization.k8s.io roles.rbac.authorization.k8s.io resourcequotas limitranges}"
SKIP_KINDS="events events.events.k8s.io endpoints endpointslices.discovery.k8s.io pods.metrics.k8s.io controllerrevisions.apps leases.coordination.k8s.io"
KCFG="$ROOT_DIR/kubeconfig"

# ---------- helpers ----------
k() { kubectl --kubeconfig "$KCFG" "$@"; }
kn() { kubectl --kubeconfig "$KCFG" -n "$NAMESPACE" "$@"; }

sha() { sha256sum "$1" | cut -d' ' -f1; }

guard_namespace() {
  local ns="$NAMESPACE"
  [[ "$ns" =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ ]] || die "некорректное имя namespace: $ns"
  if [[ "$ns" =~ ^(default|kube-.*|openshift.*|.*prod.*|.*-prd.*)$ ]]; then
    die "namespace '$ns' защищён (default/kube-*/prod). Скилл работает только с dropapp-namespace."
  fi
  local ctx; ctx="$(k config current-context 2>/dev/null || true)"
  if [[ "$ctx" =~ prod|prd ]] && [[ "${ALLOW_PROD_CONTEXT:-false}" != "true" ]]; then
    die "kube-контекст '$ctx' похож на production — остановка."
  fi
}

jenkins_token() {
  if [[ -n "${JENKINS_TOKEN_FILE:-}" && -f "${JENKINS_TOKEN_FILE}" ]]; then
    tr -d '\r\n' < "$JENKINS_TOKEN_FILE"
  elif [[ -n "${!JENKINS_TOKEN_ENV:-}" ]]; then
    printf '%s' "${!JENKINS_TOKEN_ENV}"
  else
    die "токен Jenkins не найден: задайте env \$$JENKINS_TOKEN_ENV или JENKINS_TOKEN_FILE"
  fi
}

# curl к Jenkins; учётные данные передаются через stdin-конфиг (не попадают в argv и вывод)
jcurl() {
  local token; token="$(jenkins_token)"
  if [[ -n "${JENKINS_USER:-}" ]]; then
    printf 'user = "%s:%s"\n' "$JENKINS_USER" "$token" | curl -sS -K - "$@"
  else
    curl -sS "$@"
  fi
}

# значение простого поля из JSON Jenkins (ответы ограничены ?tree=, поэтому достаточно grep/sed)
jfield() {
  local key="$1"
  grep -oE "\"$key\":(\"([^\"\\\\]|\\\\.)*\"|[^,}]*)" | head -1 | sed -E "s/^\"$key\"://; s/^\"//; s/\"$//"
}

job_url() { local u="${JENKINS_JOB_URL:?JENKINS_JOB_URL не задан}"; echo "${u%/}/"; }

# ---------- check ----------
cmd_check() {
  for t in curl kubectl sha256sum; do command -v "$t" >/dev/null || die "не найден $t"; done
  if command -v kustomize >/dev/null; then info "kustomize: $(kustomize version 2>/dev/null | head -1)"
  else info "kustomize не найден — будет использован 'kubectl kustomize'"; fi
  command -v helm >/dev/null && info "helm: $(helm version --short 2>/dev/null)" || warn "helm не найден — render с helmCharts не сработает"

  : "${KUBECONFIG_SRC:?KUBECONFIG_SRC не задан}"
  if [[ "$KUBECONFIG_SRC" =~ ^https?:// ]]; then
    info "загрузка актуального kubeconfig по ссылке"
    if [[ -n "${KUBECONFIG_URL_TOKEN_ENV:-}" && -n "${!KUBECONFIG_URL_TOKEN_ENV:-}" ]]; then
      printf 'header = "Authorization: Bearer %s"\n' "${!KUBECONFIG_URL_TOKEN_ENV}" \
        | curl -fsSL -K - -o "$KCFG.tmp" "$KUBECONFIG_SRC" || die "не удалось скачать kubeconfig"
    else
      curl -fsSL -o "$KCFG.tmp" "$KUBECONFIG_SRC" || die "не удалось скачать kubeconfig"
    fi
    mv "$KCFG.tmp" "$KCFG"
  else
    [[ -f "$KUBECONFIG_SRC" ]] || die "kubeconfig не найден: $KUBECONFIG_SRC"
    cp "$KUBECONFIG_SRC" "$KCFG"
  fi
  chmod 600 "$KCFG" 2>/dev/null || true

  info "kube-контекст: $(k config current-context)"
  guard_namespace
  kn get namespace "$NAMESPACE" -o name >/dev/null 2>&1 || k get namespace "$NAMESPACE" -o name >/dev/null \
    || die "namespace $NAMESPACE недоступен (нет доступа или не существует)"
  k auth can-i create deployments -n "$NAMESPACE" >/dev/null || die "нет прав create deployments в $NAMESPACE"
  k auth can-i delete deployments -n "$NAMESPACE" >/dev/null || die "нет прав delete deployments в $NAMESPACE"
  info "namespace $NAMESPACE: доступ есть"

  if [[ -n "${JENKINS_JOB_URL:-}" ]]; then
    local code; code="$(jcurl -o /dev/null -w '%{http_code}' "$(job_url)api/json?tree=name")"
    [[ "$code" == "200" ]] && info "Jenkins-джоба доступна" || warn "Jenkins api/json вернул HTTP $code (для remote-trigger токена это может быть нормой)"
  fi
  [[ -n "${HELM_DIR:-}" && -d "$HELM_DIR" ]] && info "HELM_DIR: $HELM_DIR" || warn "HELM_DIR не задан или не найден"
  info "check OK"
}

# ---------- build ----------
extract_image() {
  local build="$1" log="$STATE/build-console.log" desc img=""
  jcurl -o "$log" "${build}consoleText" || true
  if [[ -n "${IMAGE_REGEX:-}" ]]; then
    img="$(grep -oE "$IMAGE_REGEX" "$log" | tail -1 | sed -E "s/$IMAGE_REGEX/\\1/" || true)"
  fi
  if [[ -z "$img" ]]; then
    desc="$(jcurl "${build}api/json?tree=description" | jfield description || true)"
    [[ "$desc" =~ ^[a-zA-Z0-9._/-]+(:[0-9]+)?/[a-zA-Z0-9._/-]+:[a-zA-Z0-9._-]+$ ]] && img="$desc"
  fi
  [[ -z "$img" ]] && img="$(grep -oE 'IMAGE(_NAME)?[[:space:]]*[=:][[:space:]]*[^[:space:]"]+' "$log" | tail -1 | sed -E 's/^IMAGE(_NAME)?[[:space:]]*[=:][[:space:]]*//' || true)"
  [[ -z "$img" ]] && img="$(grep -oE 'naming to [^[:space:]]+' "$log" | tail -1 | sed 's/^naming to //' || true)"
  [[ -z "$img" ]] && img="$(grep -oE 'Successfully tagged [^[:space:]]+' "$log" | tail -1 | sed 's/^Successfully tagged //' || true)"
  if [[ -z "$img" ]]; then
    local repo tag
    repo="$(grep -oE 'The push refers to repository \[[^]]+\]' "$log" | tail -1 | sed -E 's/.*\[(.*)\]/\1/' || true)"
    tag="$(grep -oE '^[^[:space:]]+: digest: sha256' "$log" | tail -1 | sed 's/: digest.*//' || true)"
    [[ -n "$repo" && -n "$tag" ]] && img="$repo:$tag"
  fi
  img="${img%\"}"; img="${img#\"}"; img="${img#docker.io/library/}"
  echo "$img"
}

cmd_build() {
  local job; job="$(job_url)"
  local hdr="$STATE/jenkins-headers.txt" code
  trigger() {   # $1 = build | buildWithParameters
    local url="${job}$1" q="${JENKINS_PARAMS:-}"
    [[ -z "${JENKINS_USER:-}" ]] && q="${q:+$q&}token=$(jenkins_token)"   # remote-trigger токен джобы
    [[ -n "$q" ]] && url="$url?$q"
    jcurl -X POST -D "$hdr" -o "$STATE/jenkins-trigger.out" -w '%{http_code}' "$url"
  }
  info "запуск сборки: ${job}"
  if [[ -n "${JENKINS_PARAMS:-}" ]]; then code="$(trigger buildWithParameters)"; else code="$(trigger build)"; fi
  # параметризованная джоба без явных параметров: /build отвечает 400 -> запуск с параметрами по умолчанию
  [[ "$code" == "400" && -z "${JENKINS_PARAMS:-}" ]] && code="$(trigger buildWithParameters)"
  [[ "$code" == "201" || "$code" == "200" ]] || die "Jenkins вернул HTTP $code при запуске (см. $STATE/jenkins-trigger.out)"
  local queue; queue="$(grep -i '^location:' "$hdr" | tail -1 | sed -E 's/^[Ll]ocation:[[:space:]]*//; s/\r$//')"
  [[ -n "$queue" ]] || die "Jenkins не вернул Location очереди"
  queue="${queue%/}/"; info "в очереди: $queue"

  local build="" deadline=$(( $(date +%s) + ${QUEUE_TIMEOUT_SEC:-600} )) j
  while [[ -z "$build" ]]; do
    (( $(date +%s) < deadline )) || die "сборка не стартовала за ${QUEUE_TIMEOUT_SEC:-600} с"
    j="$(jcurl "${queue}api/json?tree=cancelled,why,executable[url]" || true)"
    [[ "$(echo "$j" | jfield cancelled)" == "true" ]] && die "сборка отменена в очереди"
    build="$(echo "$j" | grep -oE '"executable":\{[^}]*\}' | jfield url || true)"
    [[ -z "$build" ]] && sleep 10
  done
  build="${build%/}/"; echo "$build" > "$STATE/build-url"; info "сборка: $build"

  local building=true result="" deadline2=$(( $(date +%s) + ${BUILD_TIMEOUT_SEC:-2400} ))
  while [[ "$building" == "true" ]]; do
    (( $(date +%s) < deadline2 )) || die "сборка не завершилась за ${BUILD_TIMEOUT_SEC:-2400} с: $build"
    sleep 15
    j="$(jcurl "${build}api/json?tree=building,result" || true)"
    building="$(echo "$j" | jfield building)"; result="$(echo "$j" | jfield result)"
    [[ -z "$building" ]] && building=true
  done
  echo "$result" > "$STATE/build-result"
  if [[ "$result" != "SUCCESS" ]]; then
    jcurl "${build}consoleText" | tail -80 > "$STATE/build-console-tail.log" || true
    die "сборка завершилась с результатом $result: $build (хвост лога: $STATE/build-console-tail.log)"
  fi
  local img; img="$(extract_image "$build")"
  [[ -n "$img" ]] || die "сборка SUCCESS, но image не найден. Задайте IMAGE_REGEX (с группой) в $CONF. Лог: $STATE/build-console.log"
  echo "$img" > "$STATE/image"
  rm -f "$STATE/validated"
  info "IMAGE=$img"
}

# ---------- render ----------
cmd_render() {
  : "${HELM_DIR:?HELM_DIR не задан}"
  [[ -f "$HELM_DIR/kustomization.yaml" || -f "$HELM_DIR/kustomization.yml" || -f "$HELM_DIR/Kustomization" ]] \
    || die "в $HELM_DIR нет kustomization.yaml"
  local out="$STATE/rendered.yaml"
  if command -v kustomize >/dev/null; then kustomize build --enable-helm "$HELM_DIR" > "$out"
  else kubectl kustomize --enable-helm "$HELM_DIR" > "$out"; fi
  rm -f "$STATE/validated"
  info "render: $out ($(grep -cE '^kind:' "$out") объектов)"
  grep -E '^kind:' "$out" | sort | uniq -c
}

# ---------- validate ----------
cmd_validate() {
  local r="$STATE/rendered.yaml" errs=0
  guard_namespace
  [[ -s "$r" ]] || die "нет рендера — выполните render"
  local n; n="$(grep -cE '^kind:' "$r" || true)"; (( n > 0 )) || die "рендер пуст"
  if [[ -f "$STATE/image" ]]; then
    local img; img="$(cat "$STATE/image")"
    grep -qF "$img" "$r" && info "новый image присутствует в рендере" || { echo "FAIL: image $img не найден в рендере — версия в helm-конфиге не обновлена?"; errs=$((errs+1)); }
  else
    warn "state/image отсутствует (build не выполнялся) — проверка образа пропущена"
  fi
  local foreign; foreign="$(grep -E '^  namespace:' "$r" | sed -E 's/^  namespace:[[:space:]]*//; s/["'"'"']//g' | grep -vxF "$NAMESPACE" | sort -u || true)"
  if [[ -n "$foreign" && "${ALLOW_FOREIGN_NS:-false}" != "true" ]]; then
    echo "FAIL: объекты с чужим namespace: $foreign"; errs=$((errs+1))
  fi
  local cluster; cluster="$(grep -E '^kind:[[:space:]]*(Namespace|ClusterRole|ClusterRoleBinding|CustomResourceDefinition|PersistentVolume|StorageClass|PriorityClass|MutatingWebhookConfiguration|ValidatingWebhookConfiguration)$' "$r" | sort -u || true)"
  if [[ -n "$cluster" && "${ALLOW_CLUSTER_SCOPED:-false}" != "true" ]]; then
    echo "FAIL: cluster-scoped объекты в рендере: $(echo "$cluster" | tr '\n' ' ')"; errs=$((errs+1))
  fi
  info "server-side dry-run"
  local dry="$STATE/dry-run.txt"
  if ! kn apply --dry-run=server -f "$r" > "$dry" 2>&1; then
    if grep -i 'error' "$dry" | grep -viq 'immutable'; then
      echo "FAIL: dry-run:"; grep -i 'error' "$dry" | head -20; errs=$((errs+1))
    else
      warn "dry-run: только ошибки 'field is immutable' — допустимо, объекты будут пересозданы после wipe"
    fi
  fi
  (( errs == 0 )) || die "validate: $errs проблем — wipe/apply запрещены"
  sha "$r" > "$STATE/validated"
  info "validate OK (рендер зафиксирован: $(cut -c1-12 "$STATE/validated"))"
}

# ---------- plan-wipe / wipe ----------
cmd_plan_wipe() {
  guard_namespace
  local plan="$STATE/wipe-plan.txt" kept="$STATE/wipe-kept.txt"
  : > "$plan"; : > "$kept"
  local skip=" $SKIP_KINDS "; local protect=" $PROTECT_KINDS "
  [[ "${WIPE_PVC:-false}" == "true" ]] || protect+=" persistentvolumeclaims "
  local res
  for res in $(k api-resources --namespaced=true --verbs=list,delete -o name 2>/dev/null); do
    [[ "$skip" == *" $res "* ]] && continue
    local line name typ
    while IFS=$'\t' read -r name typ; do
      [[ -z "$name" ]] && continue
      if [[ "$protect" == *" $res "* ]] \
        || [[ "$res" == "serviceaccounts" && "$name" == "default" ]] \
        || [[ "$res" == "configmaps" && "$name" =~ ^(kube-root-ca\.crt|openshift-service-ca\.crt)$ ]] \
        || [[ "$res" == "secrets" && "$typ" == "kubernetes.io/service-account-token" ]]; then
        echo "$res/$name" >> "$kept"
      else
        echo "$res/$name" >> "$plan"
      fi
    done < <(kn get "$res" -o go-template='{{range .items}}{{if not .metadata.ownerReferences}}{{.metadata.name}}{{"\t"}}{{.type}}{{"\n"}}{{end}}{{end}}' 2>/dev/null || true)
  done
  info "к удалению ($(wc -l < "$plan")): $plan"; cat "$plan"
  info "сохраняются ($(wc -l < "$kept")): $kept"; cat "$kept"
}

cmd_wipe() {
  [[ "${1:-}" == "--confirm" && "${2:-}" == "$NAMESPACE" ]] || die "wipe требует --confirm $NAMESPACE"
  guard_namespace
  [[ -f "$STATE/validated" ]] || die "нет успешного validate — wipe запрещён"
  [[ "$(cat "$STATE/validated")" == "$(sha "$STATE/rendered.yaml")" ]] || die "рендер изменился после validate — повторите render+validate"
  [[ -f "$STATE/wipe-plan.txt" ]] || die "нет плана — выполните plan-wipe"
  if [[ ! -s "$STATE/wipe-plan.txt" ]]; then info "удалять нечего"; return 0; fi
  info "удаление $(wc -l < "$STATE/wipe-plan.txt") объектов из $NAMESPACE"
  # shellcheck disable=SC2046
  kn delete $(cat "$STATE/wipe-plan.txt") --ignore-not-found --wait=true --timeout="${WIPE_TIMEOUT:-180s}"
  local deadline=$(( $(date +%s) + 180 ))
  while [[ -n "$(kn get pods -o name 2>/dev/null)" ]]; do
    (( $(date +%s) < deadline )) || { warn "поды всё ещё завершаются:"; kn get pods; break; }
    sleep 5
  done
  info "wipe завершён"
}

# ---------- apply / scale ----------
cmd_apply() {
  guard_namespace
  [[ -f "$STATE/validated" && "$(cat "$STATE/validated")" == "$(sha "$STATE/rendered.yaml")" ]] \
    || die "рендер не прошёл validate (или изменился) — apply запрещён"
  kn apply -f "$STATE/rendered.yaml"
  info "apply выполнен"
}

target_workload() {
  if [[ -n "${DEPLOYMENT:-}" ]]; then
    [[ "$DEPLOYMENT" == */* ]] && echo "$DEPLOYMENT" || echo "deployment/$DEPLOYMENT"; return
  fi
  local list img match=""
  list="$(kn get deployments,statefulsets -o go-template='{{range .items}}{{.kind}}/{{.metadata.name}}{{"\t"}}{{range .spec.template.spec.containers}}{{.image}} {{end}}{{"\n"}}{{end}}')"
  img="$(cat "$STATE/image" 2>/dev/null || true)"
  if [[ -n "$img" ]]; then match="$(echo "$list" | grep -F " $img " | cut -f1 || true)"; [[ -z "$match" ]] && match="$(echo "$list" | grep -F "$img" | cut -f1 || true)"; fi
  [[ -z "$match" && "$(echo "$list" | grep -c .)" == "1" ]] && match="$(echo "$list" | cut -f1)"
  [[ "$(echo "$match" | grep -c .)" == "1" ]] || die "не удалось однозначно определить целевой workload; задайте DEPLOYMENT в $CONF. Кандидаты:\n$list"
  echo "$match" | tr '[:upper:]' '[:lower:]'
}

cmd_scale() {
  guard_namespace
  local n="${1:-$REPLICAS}" w; w="$(target_workload)"
  echo "$w" > "$STATE/workload"
  kn scale "$w" --replicas="$n"
  info "$w -> replicas=$n"
}

# ---------- verify ----------
cmd_verify() {
  local w; w="$(cat "$STATE/workload" 2>/dev/null || target_workload)"
  local out="$STATE/verify.txt" fails=0 degr=0
  mkdir -p "$STATE/logs"; : > "$out"
  log() { echo "$*" | tee -a "$out"; }

  log "## rollout $w"
  if ! kn rollout status "$w" --timeout="${ROLLOUT_TIMEOUT:-300s}" 2>&1 | tee -a "$out"; then fails=$((fails+1)); fi

  local sel; sel="$(kn get "$w" -o go-template='{{range $k,$v := .spec.selector.matchLabels}}{{$k}}={{$v}},{{end}}')"; sel="${sel%,}"
  log "## pods ($sel)"
  kn get pods -l "$sel" -o wide 2>&1 | tee -a "$out"
  local pods; pods="$(kn get pods -l "$sel" -o go-template='{{range .items}}{{.metadata.name}}{{"\n"}}{{end}}')"
  [[ -n "$pods" ]] || { log "FAIL: нет подов"; fails=$((fails+1)); }

  local img; img="$(cat "$STATE/image" 2>/dev/null || true)"
  local p
  for p in $pods; do
    local st; st="$(kn get pod "$p" -o go-template='{{range .status.containerStatuses}}{{.name}} ready={{.ready}} restarts={{.restartCount}} image={{.image}}{{if .state.waiting}} waiting={{.state.waiting.reason}}{{end}}{{if .lastState.terminated}} lastExit={{.lastState.terminated.reason}}/{{.lastState.terminated.exitCode}}{{end}}{{"\n"}}{{end}}')"
    log "$p: $st"
    if echo "$st" | grep -qE 'waiting=(CrashLoopBackOff|ImagePullBackOff|ErrImagePull|CreateContainerConfigError|CreateContainerError|InvalidImageName)'; then log "FAIL: $p в ошибочном состоянии"; fails=$((fails+1)); fi
    echo "$st" | grep -q 'ready=false' && { log "FAIL: $p не ready"; fails=$((fails+1)); }
    if [[ -n "$img" ]] && ! echo "$st" | grep -qF "${img##*/}"; then log "FAIL: $p запущен не с новым образом ($img)"; fails=$((fails+1)); fi
    kn logs "$p" --all-containers --tail="${LOG_TAIL:-300}" > "$STATE/logs/$p.log" 2>&1 || true
    if echo "$st" | grep -qE 'restarts=[1-9]'; then
      kn logs "$p" --all-containers --previous --tail="${LOG_TAIL:-300}" > "$STATE/logs/$p.previous.log" 2>&1 || true
      log "WARN: $p перезапускался — предыдущий лог: $STATE/logs/$p.previous.log"; degr=$((degr+1))
    fi
    local errc; errc="$(grep -cE 'ERROR|FATAL|Exception|panic:' "$STATE/logs/$p.log" || true)"
    if (( errc > 0 )); then log "WARN: $p: $errc строк ERROR/Exception в логе ($STATE/logs/$p.log)"; degr=$((degr+1)); grep -nE 'ERROR|FATAL|Exception|panic:' "$STATE/logs/$p.log" | head -15 | tee -a "$out"; fi
  done

  log "## warning events"
  kn get events --field-selector type=Warning --sort-by=.lastTimestamp 2>/dev/null | tail -20 | tee -a "$out" || true

  if [[ -n "${APP_URL:-}" ]]; then
    local url="${APP_URL%/}${HEALTH_PATH:-}" code="000" deadline=$(( $(date +%s) + ${HTTP_TIMEOUT_SEC:-120} ))
    log "## HTTP $url"
    while :; do
      code="$(curl -sk -o "$STATE/http-body.txt" -w '%{http_code}' --max-time 10 "$url" || echo 000)"
      [[ "$code" =~ ^[23] ]] && break
      (( $(date +%s) < deadline )) || break
      sleep 5
    done
    log "HTTP $code"; head -c 500 "$STATE/http-body.txt" 2>/dev/null | tee -a "$out"; echo | tee -a "$out"
    [[ "$code" =~ ^[23] ]] || { log "FAIL: приложение не отвечает успешно по $url"; fails=$((fails+1)); }
  fi

  local verdict="SUCCESS"; (( degr > 0 )) && verdict="DEGRADED"; (( fails > 0 )) && verdict="FAILED"
  log "## VERDICT: $verdict (fails=$fails, warnings=$degr)"
  [[ "$verdict" != "FAILED" ]]
}

cmd_status() {
  kn get all -o wide; echo; kn get events --sort-by=.lastTimestamp | tail -20
}

case "${1:-}" in
  check) cmd_check ;;
  build) cmd_build ;;
  render) cmd_render ;;
  validate) cmd_validate ;;
  plan-wipe) cmd_plan_wipe ;;
  wipe) shift; cmd_wipe "$@" ;;
  apply) cmd_apply ;;
  scale) shift; cmd_scale "$@" ;;
  verify) cmd_verify ;;
  status) cmd_status ;;
  *) sed -n '2,22p' "$0"; exit 2 ;;
esac
