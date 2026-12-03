<!--
=====================================================================
File        : docs/evidence.md
Assignment  : DSO202 Assignment 4
Purpose     : Command output for every task (section 9 evidence convention).
              Each item shows the command that was run and its output.
              Screenshots referenced here live in docs/screenshots/.
=====================================================================
-->
# DSO202 Assignment 4 — Evidence

## Task 1

### 1.1 Tool check (section 3.2)

Screenshot: [`screenshots/1.png`](screenshots/1.png)

```text
$ docker version --format '{{.Server.Version}}'
28.3.2
$ kind version
kind v0.32.0 go1.26.3 darwin/arm64
$ kubectl version --client
Client Version: v1.36.3
Kustomize Version: v5.8.1
$ helm version --short
v4.3.0+gbec5b06
$ git --version
git version 2.54.0 (Apple Git-157)
$ argocd version --client
argocd: v3.5.6+c2b1e30
  BuildDate: 2026-10-20T19:01:52Z
  GitCommit: c2b1e3017e2cec86b122172e861dcd026453ae44
  GitTreeState: clean
  GoVersion: go1.26.10
  Compiler: gc
  Platform: darwin/arm64
$ kubeseal --version
kubeseal version: 0.40.0
$ helm repo add sealed-secrets https://bitnami.github.io/sealed-secrets
"sealed-secrets" already exists with the same configuration, skipping
$ helm repo update
...Successfully got an update from the "sealed-secrets" chart repository
Update Complete. ⎈Happy Helming!⎈
$ helm search repo sealed-secrets/sealed-secrets --versions | head -5
NAME                            CHART VERSION   APP VERSION     DESCRIPTION
sealed-secrets/sealed-secrets   2.22.0          0.41.2          Helm chart for the sealed-secrets controller.
sealed-secrets/sealed-secrets   2.21.0          0.41.2          Helm chart for the sealed-secrets controller.
sealed-secrets/sealed-secrets   2.20.0          0.40.0          Helm chart for the sealed-secrets controller.
sealed-secrets/sealed-secrets   2.19.3          0.39.1          Helm chart for the sealed-secrets controller.
```

Result: `argocd` v3.5.6 and `kubeseal` 0.40.0 match section 3.1; the pinned chart **2.20.0** (controller 0.40.0) is available.

### 1.2 Chart contract (C1–C11)

| # | Requirement | Where it is satisfied (file → key) |
|---|---|---|
| C1 | Image repository and tag are values per tier | `values.yaml` → `database.image`, `backend.image`, `frontend.image` (`repository`, `tag`); templates use `include "tasktracker.image" .Values.<tier>.image` only; `values.schema.json` rejects `latest`/`stable`/`master`/`HEAD` |
| C2 | Per-tier config from values | `values.yaml` → `<tier>.extraEnv` (map), rendered by `_helpers.tpl` → `tasktracker.extraEnv`; shared settings in `templates/configmap.yaml` from values |
| C3 | Chart never renders a Secret; `existingSecret` | Assignment 3 `secret.yaml` removed; `values.yaml` → `existingSecret: tasktracker-credentials`; used in `db-deployment.yaml` (`secretKeyRef`) and `backend-deployment.yaml` (`envFrom.secretRef`); set in both `environments/*/values.yaml` |
| C4 | Readiness probes on all tiers | `db-deployment.yaml` → `readinessProbe.exec` (`pg_isready`); `backend-deployment.yaml` → `readinessProbe.httpGet /api/status`; `frontend-deployment.yaml` → `readinessProbe.httpGet /` |
| C5 | Sync waves db 0, backend 1, frontend 2 | `metadata.annotations.argocd.argoproj.io/sync-wave` in `db-deployment.yaml`, `db-service.yaml`, `db-pvc.yaml` ("0"), `backend-*.yaml` ("1"), `frontend-*.yaml` ("2") |
| C6 | `progressDeadlineSeconds: 120` | `backend-deployment.yaml` and `frontend-deployment.yaml` → `spec.progressDeadlineSeconds` |
| C7 | Requests and limits on every container | `values.yaml` → `<tier>.resources` (required by `values.schema.json`), rendered unconditionally into each container |
| C8 | No Namespace / ResourceQuota / LimitRange / Role / RoleBinding | Assignment 3 `governance.yaml` removed; these now live in `platform/<env>/quota-and-limits.yaml` and `platform/<env>/rbac.yaml` |
| C9 | Ingress disabled by default | The chart has no Ingress template |
| C10 | Frontend NodePort, port is a value | `frontend-service.yaml` → `type`/`nodePort` from `frontend.service`; `environments/dev/values.yaml` → `30080`, `environments/staging/values.yaml` → `30081` |
| C11 | `helm lint` / `helm template` succeed for both environments | Output below |

Other changes from Assignment 3: the Helm test Pod (`templates/tests/`) was removed because the smoke-test Job (Task 5) replaces it and Argo CD would otherwise have to whitelist `Pod`; `environment` now allows `dev`/`staging`. Assignment 2 contained no Role/RoleBinding, so `platform/<env>/rbac.yaml` (read-only `tasktracker-viewer` Role bound to group `dso202-developers`) was written for this assignment.

### 1.3 helm lint (both environments) and rendered kinds

Screenshot: [`screenshots/2.png`](screenshots/2.png)

```text
$ helm lint charts/tasktracker -f environments/dev/values.yaml
==> Linting charts/tasktracker
[INFO] Chart.yaml: icon is recommended

1 chart(s) linted, 0 chart(s) failed
$ helm lint charts/tasktracker -f environments/staging/values.yaml
==> Linting charts/tasktracker
[INFO] Chart.yaml: icon is recommended

1 chart(s) linted, 0 chart(s) failed
$ helm template tasktracker charts/tasktracker -f environments/dev/values.yaml | grep '^kind:' | sort | uniq -c
   1 kind: ConfigMap
   3 kind: Deployment
   1 kind: PersistentVolumeClaim
   3 kind: Service
```

Rendered kinds (needed for the Task 3 whitelist): ConfigMap, Deployment, PersistentVolumeClaim, Service. The `Job` from the Task 5 smoke test is added later. No Secret, Namespace, ResourceQuota, LimitRange, Role or RoleBinding is rendered (C3, C8).

### 1.4 Cluster creation

Screenshots: [`screenshots/3.png`](screenshots/3.png) (creation), [`screenshots/4.png`](screenshots/4.png) (nodes Ready)

The clusters left from earlier work (`dso202`, which held host port 30080, and `kind`) were deleted first.

```text
$ kind get clusters
dso202
kind
$ kind delete cluster --name dso202
Deleted nodes: ["dso202-worker2" "dso202-worker" "dso202-control-plane"]
$ kind delete cluster --name kind
Deleted nodes: ["kind-control-plane"]
$ kind create cluster --name dso202-gitops --config cluster/kind-cluster.yaml
Creating cluster "dso202-gitops" ...
 ✓ Ensuring node image (kindest/node:v1.36.1)
 ✓ Preparing nodes
 ✓ Writing configuration
 ✓ Starting control-plane
 ✓ Installing CNI
 ✓ Installing StorageClass
 ✓ Joining worker nodes
Set kubectl context to "kind-dso202-gitops"
$ kubectl config current-context
kind-dso202-gitops
$ kubectl get nodes
NAME            STATUS   ROLES           AGE   VERSION
control-plane   Ready    control-plane   65s   v1.36.1
worker-node-1   Ready    <none>          56s   v1.36.1
worker-node-2   Ready    <none>          56s   v1.36.1
$ docker ps --filter name=dso202-gitops --format '{{.Names}}   {{.Ports}}'
dso202-gitops-control-plane   127.0.0.1:30080->30080/tcp, 127.0.0.1:64000->6443/tcp
dso202-gitops-worker2
dso202-gitops-worker
```

Host port **30080** is mapped on the control-plane node.

## Task 2

### 2.1 Render check (before applying)

Screenshot: [`screenshots/5.png`](screenshots/5.png)

```text
$ kubectl kustomize bootstrap/argocd | grep -E '^kind: (Deployment|StatefulSet)' | sort | uniq -c
   6 kind: Deployment
   1 kind: StatefulSet
$ kubectl kustomize bootstrap/argocd | grep 'image:' | sort -u
        image: ghcr.io/dexidp/dex:v2.45.1
        image: public.ecr.aws/docker/library/redis:8.2.3-alpine
        image: quay.io/argoproj/argocd:v3.5.6
```

All 59 namespaced objects render into `argocd`. No image comes from Docker Hub; Argo CD is pinned to `v3.5.6`.

### 2.2 Server-side apply, Pods and CRDs

Screenshot: [`screenshots/6.png`](screenshots/6.png)

```text
$ kubectl apply -k bootstrap/argocd --server-side --force-conflicts
$ kubectl wait --for=condition=Available deployment --all -n argocd --timeout=600s
$ kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=600s
$ kubectl get pods -n argocd
NAME                                                READY   STATUS    RESTARTS   AGE
argocd-application-controller-0                     1/1     Running   0          16m
argocd-applicationset-controller-58bb5c7479-t4v8z   1/1     Running   0          16m
argocd-dex-server-dd6b85d9c-2dtn5                   1/1     Running   0          16m
argocd-notifications-controller-6b85c65458-4stnx    1/1     Running   0          16m
argocd-redis-869b85489d-nrpj4                       1/1     Running   0          16m
argocd-repo-server-5bf66565cd-hx9sd                 1/1     Running   0          16m
argocd-server-7474bb8f76-jpwxl                      1/1     Running   0          16m
$ kubectl get crd | grep argoproj.io
applications.argoproj.io      2026-12-03T15:16:10Z
applicationsets.argoproj.io   2026-12-03T15:16:11Z
appprojects.argoproj.io       2026-12-03T15:16:11Z
```

Seven Pods `Running`; the three Argo CD CRDs exist.

### 2.3 Sign-in and local settings

Screenshots: [`screenshots/7.png`](screenshots/7.png) (settings and versions), [`screenshots/8.png`](screenshots/8.png) (UI after sign-in as `admin`)

```text
$ kubectl port-forward svc/argocd-server -n argocd 8080:443     # separate terminal
$ argocd admin initial-password -n argocd                        # value not recorded
$ argocd login localhost:8080 --username admin --insecure
$ kubectl get configmap argocd-cm -n argocd -o yaml | grep -E 'timeout.reconciliation|accounts.reviewer|health.argoproj.io_Application'
  accounts.reviewer: login
  resource.customizations.health.argoproj.io_Application: |
  timeout.reconciliation: 60s
  timeout.reconciliation.jitter: 10s
$ argocd version
argocd: v3.5.6+c2b1e30
  BuildDate: 2026-10-20T19:01:52Z
  GitCommit: c2b1e3017e2cec86b122172e861dcd026453ae44
  GitTreeState: clean
  GoVersion: go1.26.10
  Compiler: gc
  Platform: darwin/arm64
argocd-server: v3.5.6
  BuildDate: 2026-10-20T18:33:20Z
  GitCommit: c2b1e3017e2cec86b122172e861dcd026453ae44
  GitTreeState: clean
  GitTag: v3.5.6
  GoVersion: go1.26.10
  Compiler: gc
  Platform: linux/arm64
  Kustomize Version: v5.8.1 2026-02-09T16:15:27Z
  Helm Version: v4.2.1+gd591a19
  Kubectl Version: v0.36.1
  Jsonnet Version: v0.22.0
```

All three `argocd-cm` settings from Listing 4 are present; client and server are both v3.5.6.

## Task 3

### 3.1 Whitelist compared with the chart (step 1)

`helm template` (Task 1.3) renders ConfigMap, Deployment, PersistentVolumeClaim, Service; Task 5 adds the Job hook. Final `namespaceResourceWhitelist` in `argocd/projects/dso202.yaml`:

| group | kind | reason |
|---|---|---|
| apps | Deployment | db, backend, frontend |
| "" | Service | three Services |
| "" | ConfigMap | shared settings |
| "" | PersistentVolumeClaim | **added** — the chart renders the database PVC itself (comment in file) |
| batch | Job | PostSync smoke test (Task 5) |

`StatefulSet` and `ServiceAccount` from the brief's listing were **removed** because this chart renders neither. Namespace, ResourceQuota, LimitRange, Role, RoleBinding and SealedSecret are not listed; `clusterResourceWhitelist: []`.

Repository note: the assignment is delivered from the module repository `https://github.com/Kinleyjigs/DSO202_practicals.git` with paths under `Assignments/Assignment-4/`; this URL is spelled identically in every project and Application.

### 3.2 Bootstrap and result (steps 4–5)

Screenshots: [`screenshots/9.png`](screenshots/9.png) (CLI), [`screenshots/10.png`](screenshots/10.png) (root resource tree in the UI)

```text
$ kubectl apply -f bootstrap/root
appproject.argoproj.io/platform created
application.argoproj.io/root created
$ kubectl get appproject,application -n argocd
NAME                              AGE
appproject.argoproj.io/default    113m
appproject.argoproj.io/dso202     23s
appproject.argoproj.io/platform   101m

NAME                                     SYNC STATUS   HEALTH STATUS
application.argoproj.io/root             Synced        Healthy
application.argoproj.io/sealed-secrets   Synced        Healthy
$ argocd app get root
Name:               argocd/root
Project:            platform
Server:             https://kubernetes.default.svc
Namespace:          argocd
Source:
- Repo:             https://github.com/Kinleyjigs/DSO202_practicals.git
  Target:           main
  Path:             Assignments/Assignment-4/argocd
Sync Policy:        Automated (Prune)
Sync Status:        Synced to main (9fc249a)
Health Status:      Healthy

GROUP        KIND         NAMESPACE  NAME            STATUS  HEALTH   HOOK  MESSAGE
argoproj.io  AppProject   argocd     dso202          Synced                 appproject.argoproj.io/dso202 created
argoproj.io  Application  argocd     sealed-secrets  Synced  Healthy        application.argoproj.io/sealed-secrets created
$ argocd proj get dso202
Name:                        dso202
Description:                 Task Tracker workloads for the dev and staging environments
Destinations:                https://kubernetes.default.svc,dso202-dev
                             https://kubernetes.default.svc,dso202-staging
Repositories:                https://github.com/Kinleyjigs/DSO202_practicals.git
Allowed Cluster Resources:   <none>
```

`dso202` appears in the resource list of `root` ("appproject.argoproj.io/dso202 created"), so it was created by the root Application from Git, not by hand. (`sealed-secrets` is already listed because the Task 4 commit was pushed while the root was still waiting for its first clone — see 3.3.)

### 3.3 Troubleshooting: first clone of a large repository on a slow link

The root first stayed `Unknown` with `ComparisonError: ... context deadline exceeded`. Diagnosis from the repo-server log:

```text
$ kubectl logs -n argocd deploy/argocd-repo-server | grep fetch
"`git fetch origin --tags --force --prune` failed timeout after 1m30s"
```

Cause: the module repository is ~35 MB (screenshots of earlier work) and the connection measured 17–40 KB/s, so the first full clone could not finish within the 90 s git timeout / 60 s controller timeout. Fix, committed to the bootstrap layer and re-applied by hand (it is not managed by the root):

- `bootstrap/argocd/argocd-repo-server-patch.yaml` — `ARGOCD_EXEC_TIMEOUT=60m` (later also `http.version=HTTP/1.1` after `curl 92 HTTP/2 stream ... CANCEL` errors).
- `bootstrap/argocd/argocd-cmd-params-cm-patch.yaml` — `controller.repo.server.timeout.seconds` / `server.repo.server.timeout.seconds` = 3600, followed by a restart of the controller and API server.

Several attempts still broke when the connection dropped (`early EOF`); the clone completed at 23:19 after moving to a better network. Later fetches are incremental and take seconds.

## Task 4

### 4.1 Controller installed through Git (step 1)

Screenshot: [`screenshots/11.png`](screenshots/11.png)

`argocd/applications/sealed-secrets.yaml` was committed and pushed; the root Application created the `sealed-secrets` Application, which installed chart 2.20.0 from the public Helm repository. Nothing was applied by hand.

```text
$ kubectl get applications -n argocd
NAME             SYNC STATUS   HEALTH STATUS
root             Synced        Healthy
sealed-secrets   Synced        Healthy
$ kubectl get pods -n sealed-secrets
NAME                                        READY   STATUS    RESTARTS   AGE
sealed-secrets-controller-8b5ffdf69-kfqpp   1/1     Running   0          5m20s
$ kubectl get crd sealedsecrets.bitnami.com
NAME                        CREATED AT
sealedsecrets.bitnami.com   2026-12-03T17:19:31Z
```

### 4.2 Sealing-key backup (step 2) and sealing (steps 3–4)

Screenshot: [`screenshots/12.png`](screenshots/12.png)

The backup is stored **outside every repository**, in `~/dso202-keys/` (the brief's `../dso202-keys` would have been inside the `DSO202_practicals` working tree, where a careless `git add` could commit it). Its contents are never displayed.

```text
$ mkdir -p ~/dso202-keys
$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ~/dso202-keys/sealing-key.backup.yaml
$ chmod 600 ~/dso202-keys/sealing-key.backup.yaml
$ ls -l ~/dso202-keys/
-rw-------  1 yontenkinleytenzin  staff  7088  3 Dec 23:26 sealing-key.backup.yaml
```

Plaintext inputs were typed in an editor (not on the command line) into `secrets-plain/dev.env` and `secrets-plain/staging.env` (mode 600, git-ignored); dev and staging passwords differ. Sealing:

```text
$ export SEALED_SECRETS_CONTROLLER_NAMESPACE=sealed-secrets
$ kubectl create secret generic tasktracker-credentials --namespace dso202-dev \
    --from-env-file=secrets-plain/dev.env --dry-run=client -o yaml \
    | kubeseal --format yaml > platform/dev/tasktracker-credentials.sealed.yaml
$ kubectl create secret generic tasktracker-credentials --namespace dso202-staging \
    --from-env-file=secrets-plain/staging.env --dry-run=client -o yaml \
    | kubeseal --format yaml > platform/staging/tasktracker-credentials.sealed.yaml
$ ls -l platform/*/tasktracker-credentials.sealed.yaml
-rw-r--r--  1 ...  3215  3 Dec 23:36 platform/dev/tasktracker-credentials.sealed.yaml
-rw-r--r--  1 ...  3239  3 Dec 23:36 platform/staging/tasktracker-credentials.sealed.yaml
$ git status --short --ignored .
?? platform/dev/tasktracker-credentials.sealed.yaml
?? platform/staging/tasktracker-credentials.sealed.yaml
!! secrets-plain/
```

Both files are `kind: SealedSecret`, name `tasktracker-credentials`, namespaces `dso202-dev` / `dso202-staging`, keys `DB_USER`, `DB_PASSWORD`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, every value ciphertext (`Ag...`).

*Mistake found and corrected:* on the first attempt the dev values were saved to `Assignment-4/dev.env` (not git-ignored) instead of `secrets-plain/dev.env`, and the sealed outputs were empty. The file was moved into `secrets-plain/` before any `git add`, and sealing was repeated. Nothing was committed (verified by the history search in 4.4).

### 4.3 Platform layer delivered from Git (steps 5–6)

Screenshot: [`screenshots/13.png`](screenshots/13.png)

`platform/dev/`, `platform/staging/` and `argocd/applications/platform-{dev,staging}.yaml` were committed (`4b9a9f0`). The root created both platform Applications in wave -1, after the controller (wave -2) was Healthy.

```text
$ kubectl get applications -n argocd
NAME               SYNC STATUS   HEALTH STATUS
platform-dev       Synced        Healthy
platform-staging   Synced        Healthy
root               Synced        Healthy
sealed-secrets     Synced        Healthy
$ kubectl get namespaces | grep dso202
dso202-dev           Active   104s
dso202-staging       Active   104s
$ kubectl get sealedsecret -n dso202-dev
NAME                      STATUS   SYNCED   AGE
tasktracker-credentials            True     103s
$ kubectl get sealedsecret -n dso202-staging
NAME                      STATUS   SYNCED   AGE
tasktracker-credentials            True     103s
$ kubectl describe secret tasktracker-credentials -n dso202-dev      # Data section
DB_PASSWORD:        19 bytes
DB_USER:            8 bytes
POSTGRES_PASSWORD:  19 bytes
POSTGRES_USER:      8 bytes
$ kubectl describe secret tasktracker-credentials -n dso202-staging  # Data section
DB_PASSWORD:        23 bytes
DB_USER:            8 bytes
POSTGRES_PASSWORD:  23 bytes
POSTGRES_USER:      8 bytes
$ kubectl get resourcequota,limitrange -n dso202-dev
NAME                         REQUEST                                                 LIMIT
resourcequota/dso202-quota   pods: 0/10, requests.cpu: 0/2, requests.memory: 0/2Gi   limits.cpu: 0/4, limits.memory: 0/4Gi
NAME                           CREATED AT
limitrange/dso202-limitrange   2026-12-03T17:39:13Z
$ kubectl get role,rolebinding -n dso202-staging
role.rbac.authorization.k8s.io/tasktracker-viewer
rolebinding.rbac.authorization.k8s.io/tasktracker-viewer-binding   Role/tasktracker-viewer
```

The Secret `tasktracker-credentials` exists in both namespaces with the four keys, created by the controller from the SealedSecrets (`SYNCED True`); the different password lengths confirm dev and staging differ.

*Re-seal:* a pre-check showed the username `taskuser` already appears in the history of Assignments 1–3 (the Assignment 3 chart had `username: taskuser`), so the step-7 search for it would not be empty. Before any database was created, the users were changed to environment-specific names that were never committed (`tt_dev_owner`, `tt_stg_owner` — usernames are not secret), both files were re-sealed and committed (`a86468b`). After the root picked up the commit:

```text
$ kubectl describe secret tasktracker-credentials -n dso202-dev | grep USER
DB_USER:            12 bytes
POSTGRES_USER:      12 bytes
$ kubectl describe secret tasktracker-credentials -n dso202-staging | grep USER
DB_USER:            12 bytes
POSTGRES_USER:      12 bytes
```

### 4.4 No plaintext in Git (step 7)

Screenshot: [`screenshots/14.png`](screenshots/14.png)

Each distinct credential value was searched for in the **entire history of all branches**. The value is read from the git-ignored input file, so it never appears on screen or in this document. Keys tested: dev `DB_USER`, dev `DB_PASSWORD`, staging `DB_USER`, staging `DB_PASSWORD` (the `POSTGRES_*` values are identical to the `DB_*` values).

```text
$ for e in dev staging; do for k in DB_USER DB_PASSWORD; do
    echo "== $e $k: searching all history"
    git log -p --all -S"$(grep "^$k=" secrets-plain/$e.env | cut -d= -f2-)" | head
  done; done
== dev DB_USER: searching all history
== dev DB_PASSWORD: searching all history
== staging DB_USER: searching all history
== staging DB_PASSWORD: searching all history
$ git status --short --ignored .
!! secrets-plain/
$ ls -l ~/dso202-keys/
-rw-------  1 yontenkinleytenzin  staff  7088  3 Dec 23:26 sealing-key.backup.yaml
$ rm secrets-plain/*.env
```

Every search printed nothing: no credential value exists in any commit. The plaintext inputs were then deleted; the values are kept outside the computer's repositories.

## Task 5

## Task 6

## Task 7

## Task 8

## Task 9
