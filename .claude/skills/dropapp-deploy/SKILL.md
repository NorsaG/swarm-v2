---
name: dropapp-deploy
description: Deploy an application to a dropapp (dev Kubernetes namespace) - trigger the Jenkins build, take the built image, bump the version in the helm/kustomize config, render it, and only if the render is valid wipe the namespace, apply the new config, scale up and verify the rollout (statuses, logs, events, HTTP). Use when the user asks to deploy/redeploy an app to a dropapp.
argument-hint: kubeconfig=<path|url> app_url=<url> jenkins_token=<env:VAR|file:path> jenkins_job=<url> namespace=<ns> helm=<dir|git-url> [replicas=1] [deployment=<name>] [params=K=V&K2=V2] [yes]
disable-model-invocation: true
---

<!--
НАВИГАЦИЯ
Что это: общий скилл деплоя в dropapp (не зависит от стека). Запуск: /dropapp-deploy <параметры>.
Исполнитель шагов: scripts/dropapp.sh (подкоманды check|build|render|validate|plan-wipe|wipe|apply|scale|verify|status).
Рабочая папка: .dropapp/ в корне репозитория (в .gitignore): dropapp.conf, kubeconfig, state/.
Безопасность: секреты не печатаются и не читаются Claude; wipe только после validate того же рендера и подтверждения.
Может использоваться qa-engineer как способ развёртывания именованного окружения (STACK.md §12).
-->

# Deploy to dropapp

Pipeline (each step must succeed before the next; stop and report on the first failure):

```
0 params → 1 check → 2 build (Jenkins → image) → 3 bump version in helm config → 4 render (kustomize)
→ 5 validate ──fail──▶ STOP (nothing in the cluster was touched)
        │ ok
        ▼
6 plan-wipe → [confirm] → 7 wipe → 8 apply → 9 scale (default 1) → 10 verify → report
```

Script: `bash .claude/skills/dropapp-deploy/scripts/dropapp.sh <step>` — run from the repository root.

## 0. Parameters

Required (from `$ARGUMENTS`, `key=value`; ask the user only for the ones that are missing):

| # | Argument | Config key | Meaning |
|---|---|---|---|
| 1 | `kubeconfig` | `KUBECONFIG_SRC` | path or https URL of the current kube.conf (downloaded on every `check`, so it is always fresh) |
| 2 | `app_url` | `APP_URL` | base URL of the app in the dropapp (used for the HTTP check) |
| 3 | `jenkins_token` | `JENKINS_TOKEN_ENV` / `JENKINS_TOKEN_FILE` | Jenkins access token — see "Secrets" |
| 4 | `jenkins_job` | `JENKINS_JOB_URL` | URL of the Jenkins job that builds the app |
| 5 | `namespace` | `NAMESPACE` | dropapp namespace |
| 6 | `helm` | `HELM_DIR` | directory with `kustomization.yaml` (+ helm chart / values), or a git URL |

Optional: `jenkins_user` (`JENKINS_USER`; with it the token is a user API token, without it — the job's "Trigger builds remotely" token), `params` (`JENKINS_PARAMS`, e.g. `BRANCH=feature/x`), `replicas` (`REPLICAS`, default 1), `deployment` (`DEPLOYMENT`, when there are several workloads), `health_path` (`HEALTH_PATH`, e.g. `/actuator/health`), `image_regex` (`IMAGE_REGEX`, ERE with one capture group, when the image is not found automatically), `wipe_pvc=true`, `yes` (skip the wipe confirmation — only if the user wrote it explicitly).

If `.dropapp/dropapp.conf` already exists, reuse it and override only the keys given now. Write it with the Write tool:

```bash
# .dropapp/dropapp.conf — no secret values here
KUBECONFIG_SRC="https://…/kube.conf"        # or a local path
KUBECONFIG_URL_TOKEN_ENV=""                 # env var name with a bearer token, if the URL needs auth
APP_URL="https://my-app.dropapp.example"
HEALTH_PATH="/actuator/health"
JENKINS_JOB_URL="https://jenkins.example/job/team/job/my-app/"
JENKINS_USER=""
JENKINS_TOKEN_ENV="JENKINS_TOKEN"
JENKINS_TOKEN_FILE=""
JENKINS_PARAMS=""
NAMESPACE="dropapp-my-app"
HELM_DIR="deploy/overlays/dropapp"
REPLICAS=1
DEPLOYMENT=""
IMAGE_REGEX=""
WIPE_PVC=false
```

Ensure `.dropapp/` is listed in `.gitignore` (add it if not).

**Secrets.**
- `jenkins_token=env:NAME` → `JENKINS_TOKEN_ENV="NAME"` (preferred; the user exports the variable before starting Claude).
- `jenkins_token=file:path` → `JENKINS_TOKEN_FILE="path"`.
- If the user pasted the raw token: write it to `.dropapp/jenkins.token` (one line), set `JENKINS_TOKEN_FILE=".dropapp/jenkins.token"`, and tell the user that the token is now in the chat history and should be rotated after use.
- Never echo, cat, or Read the token, `.dropapp/kubeconfig`, or the kubeconfig source. Never put secrets into commit messages, reports or the conf file.

**Helm config given as a git URL**: `git clone --depth 1 <url> .dropapp/helm-src` (branch from `#ref` if given), then set `HELM_DIR` to the directory inside it that holds `kustomization.yaml` (find it with Glob; ask if there are several overlays).

## 1. check
`dropapp.sh check` — tools, fresh kubeconfig, current context, namespace access/RBAC, Jenkins reachability.
The script refuses `default`, `kube-*`, `*prod*` namespaces and production-looking contexts. Do not work around this guard.

## 2. build
`dropapp.sh build` — triggers the job, waits for the queue and the build (polling, timeouts `QUEUE_TIMEOUT_SEC=600`, `BUILD_TIMEOUT_SEC=2400`), requires `SUCCESS`, extracts the image into `.dropapp/state/image`.
Run it with the Bash `timeout` set to the maximum (600000 ms) or `run_in_background: true` and wait for the notification — builds are long.
Image lookup order: `IMAGE_REGEX` → build description → `IMAGE=`/`IMAGE_NAME:` in the console → `naming to …` (buildkit) → `Successfully tagged …` → `The push refers to repository […]` + `<tag>: digest`.
- Build failed → report the build URL and the cause from `state/build-console-tail.log` (first real error, not the whole log). STOP.
- Image not found → show the relevant console lines (grep `state/build-console.log` for `image|tag|push`), propose an `IMAGE_REGEX`, ask the user. STOP.

## 3. Bump the version in the helm config (you do this, not the script)
New version = the tag of the image from `state/image` (`registry/repo/name:TAG`).
1. Find where the image/version is set in `HELM_DIR` and the files it references (Grep for the image repository name and for `tag:`). Typical places:
   - `kustomization.yaml` → `helmCharts[].valuesInline.image.tag` or `helmCharts[].valuesFile` → `image.tag`;
   - `values*.yaml` → `image.tag` (or `image.repository` + `image.tag`, or a single `image:` string);
   - `kustomization.yaml` → `images[].newTag` / `newName`;
   - `Chart.yaml` → `appVersion` (only if the templates use it for the image).
2. Change only those values (repository too, if the built image repository differs). Do not touch anything else; keep formatting and quoting.
3. Show the diff (`git -C <repo> diff -- <files>` if it is a git repo, otherwise the old→new values).
4. Never commit or push the helm config unless the user asks.

## 4. render
`dropapp.sh render` — `kustomize build --enable-helm` (falls back to `kubectl kustomize --enable-helm`) into `state/rendered.yaml`, prints object kinds.

## 5. validate — the gate before anything destructive
`dropapp.sh validate`:
- the render is non-empty;
- the new image is present (catches a missed bump);
- no objects in a foreign namespace;
- no cluster-scoped kinds;
- `kubectl apply --dry-run=server` is OK (only "field is immutable" errors are tolerated, because objects are recreated after the wipe).

On success it records the render hash; `wipe` and `apply` refuse any other render.
**If validate fails — STOP. The cluster was not changed.** Report the problems and fix suggestions.

## 6–7. plan-wipe → confirm → wipe
1. `dropapp.sh plan-wipe` — lists all top-level objects in the namespace to delete. Objects with an owner are removed by cascade.
   - Always kept: RoleBindings, Roles, ResourceQuotas, LimitRanges, `serviceaccount/default`, `kube-root-ca.crt`, service-account token secrets.
   - PVCs are kept unless `WIPE_PVC=true`.
2. Show the plan (counts by kind + the list) and ask the user to confirm with AskUserQuestion, naming the namespace and context.
   - Skip the question only if the user passed `yes` in this invocation.
   - Do not reuse an earlier confirmation for a new run.
3. `dropapp.sh wipe --confirm <namespace>` — deletes, waits until the pods are gone.

## 8–9. apply → scale
- `dropapp.sh apply`.
- `dropapp.sh scale [N]` — default `REPLICAS` (1). The target workload is `DEPLOYMENT`, or the Deployment/StatefulSet running the new image, or the only one. If it is ambiguous, ask the user, set `DEPLOYMENT` and repeat.

## 10. verify
`dropapp.sh verify` checks:
- `rollout status` (`ROLLOUT_TIMEOUT=300s`);
- pod states: ready, restarts, CrashLoopBackOff / ImagePullBackOff / config errors;
- that the pods run the new image;
- the last Warning events;
- logs (current and `--previous` after restarts) saved to `state/logs/`, with ERROR/Exception lines extracted;
- HTTP `APP_URL+HEALTH_PATH` with retries for up to 120 s.

Verdict: `SUCCESS` | `DEGRADED` (running, but restarts/errors in logs) | `FAILED`.

On `FAILED`/`DEGRADED` diagnose before reporting:
- read the logs (`state/logs/*.log`, previous logs first);
- read `kubectl describe pod` (via `dropapp.sh status`, or `kubectl --kubeconfig .dropapp/kubeconfig -n <ns> describe pod <pod>`);
- classify the cause:
  - image pull (registry/credentials/tag);
  - config (missing ConfigMap/Secret/env);
  - probe failures (path/port/timeout);
  - app startup exception (quote the first root-cause stack frame);
  - resources (OOMKilled, limits, quota).

Do not "fix" the cluster by hand (no `kubectl edit/patch`). Propose the fix in the helm config and redeploy only if the user agrees.

## Report (final answer)

```
## DROPAPP DEPLOY — <VERDICT>
- namespace / context:  <ns> / <context>
- build:                <build url> → <image>
- helm config change:   <file>: <old> → <new>
- render:               <N objects>, validate OK
- wipe:                 <M objects deleted> (kept: …)
- workload:             <kind/name> replicas=<n>, ready <x/n>, restarts <r>
- HTTP:                 <url> → <code>
- problems:             <none | cause + evidence (log lines/events) + proposed fix>
- artifacts:            .dropapp/state/ (rendered.yaml, verify.txt, logs/)
```

## Troubleshooting
- Jenkins `403` + "No valid crumb" → set `JENKINS_USER` (API-token auth is CSRF-exempt), or ask the user to enable remote trigger on the job.
- `401` → the token is wrong or expired; ask the user for a new one (never print the old one).
- Remote-trigger token without `JENKINS_USER` → triggering works, but polling the queue/build may need read access. If polling returns 403, ask for `JENKINS_USER` + API token.
- `--enable-helm` errors → install `helm`, or check `helmCharts[].repo`/version access.
- Windows: run the script via Git Bash (`bash …/dropapp.sh`).
