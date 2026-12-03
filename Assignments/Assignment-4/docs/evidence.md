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

### 5.1 Smoke test, baseline tag, Applications (steps 1–3)

- `charts/tasktracker/templates/smoke-test-job.yaml` (Listing 13) added; the Service name is rendered from the chart helper (`tasktracker-backend`). Its resources were raised from the listing's 10m/16Mi to **50m/64Mi** because the Assignment 2 LimitRange sets a per-container minimum of 50m CPU / 64Mi memory.
- Chart, smoke test and both values files committed, then `git tag -a v1.0.0 -m "Baseline release: images 1.0"` and `git push origin v1.0.0`.
- `argocd/applications/tasktracker-dev.yaml` (main, automated, prune + self-heal) and `tasktracker-staging.yaml` (tag v1.0.0, **no automated block**) committed (`c0b8ca2`). The chart now renders exactly the whitelisted kinds: ConfigMap, Deployment, Job, PersistentVolumeClaim, Service.

### 5.2 Wave order in dev (step 4)

Screenshots: [`screenshots/15.png`](screenshots/15.png) (Pod watch), [`screenshots/16.png`](screenshots/16.png) (Application watch)

```text
$ kubectl get pods -n dso202-dev -w
tasktracker-db-55d76cc754-vb2g2        0/1     Pending             0          0s
tasktracker-db-55d76cc754-vb2g2        0/1     ContainerCreating   0          4s
tasktracker-db-55d76cc754-vb2g2        1/1     Running             0          106s     <- wave 0 Ready
tasktracker-backend-7c9bbf44fd-gk89s   0/1     Pending             0          0s       <- wave 1 created only now
...
tasktracker-backend-7c9bbf44fd-j88n7   1/1     Running             0          4m15s    <- wave 1 Ready
tasktracker-frontend-84cc69686c-zd6ds  0/1     Pending             0          0s       <- wave 2 created only now
tasktracker-frontend-84cc69686c-zd6ds  1/1     Running             0          91s
tasktracker-smoke-test-nbxpf           0/1     Pending             0          0s       <- PostSync hook
tasktracker-smoke-test-nbxpf           1/1     Running             0          12s
tasktracker-smoke-test-nbxpf           0/1     Completed           0          13s
```

The database Pod became Ready before the backend Pod was created, and the backend before the frontend (waves 0, 1, 2); the smoke-test Job ran once after the frontend was Ready.

**Incident found by the wave gate.** The first backend Pod stayed `0/1` for minutes. Diagnosis:

```text
$ kubectl logs -n dso202-dev deploy/tasktracker-backend
[db] not reachable yet (28P01), retrying in 2000ms
$ kubectl logs -n dso202-dev deploy/tasktracker-db | grep FATAL
FATAL:  password authentication failed for user "tt_dev_owner"
```

Comparing SHA-256 fingerprints of the Secret keys (values never displayed) showed `DB_PASSWORD` ≠ `POSTGRES_PASSWORD` in both environments: the two lines of the hand-typed input files differed. Because health gates the waves, the frontend and smoke test were never started against a broken backend. Fix: the password is now stored **once** per environment and both lines are generated from it; both environments were re-sealed and committed (`f311d34`); the already-initialised dev database password was updated with `ALTER USER` through `kubectl exec ... psql` (data, not a Kubernetes object); the backend Pod was deleted so its ReplicaSet recreated it with the new Secret (no drift from Git). The history search of 4.4 was repeated for the new passwords: 0 commits.

### 5.3 Smoke test and dev Application (step 4)

Screenshot: [`screenshots/17.png`](screenshots/17.png)

```text
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   OutOfSync     Missing
$ kubectl get job -n dso202-dev
NAME                     STATUS     COMPLETIONS   DURATION   AGE
tasktracker-smoke-test   Complete   1/1           15s        22m
$ kubectl logs job/tasktracker-smoke-test -n dso202-dev
[{"id":1,"title":"Set up kind cluster",...},{"id":2,"title":"Write namespace manifest",...},{"id":3,"title":"Wire ConfigMap and Secret",...}]
smoke test passed on attempt 1
$ curl -s -o /dev/null -w "%{http_code}" http://localhost:30080
200
```

### 5.4 CRUD cycle in dev (step 4)

Screenshots: [`screenshots/18.png`](screenshots/18.png) (create), [`screenshots/19.png`](screenshots/19.png) (update — task #5 "assignment 4 / gitops test" set to *done*), [`screenshots/20.png`](screenshots/20.png) (delete). The page shows **BACKEND + DB ONLINE**. The browser reaches the backend through `kubectl port-forward -n dso202-dev svc/tasktracker-backend 8082:8080` (`frontend.backendUrl` in `environments/dev/values.yaml`).

Resource tree of `tasktracker-dev` in the UI: [`screenshots/21.png`](screenshots/21.png).

### 5.5 Staging: manual gate and first sync (step 5)

Before the sync — screenshot [`screenshots/22.png`](screenshots/22.png):

```text
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   OutOfSync     Missing
$ argocd app get tasktracker-staging
  Target:           v1.0.0
Sync Policy:        Manual
Sync Status:        OutOfSync from v1.0.0 (9ad2f43)
Health Status:      Missing
(ConfigMap, PVC, 3 Services, 3 Deployments: all OutOfSync / Missing)
```

After `argocd app sync tasktracker-staging` — screenshot [`screenshots/23.png`](screenshots/23.png):

```text
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy
$ argocd app get tasktracker-staging
  Target:           v1.0.0
Sync Policy:        Manual
Sync Status:        Synced to v1.0.0 (9ad2f43)
Health Status:      Healthy
$ kubectl get pods,svc -n dso202-staging
pod/tasktracker-backend-5b67b5b74b-pk788    1/1     Running
pod/tasktracker-db-6b64c58998-zkb99         1/1     Running
pod/tasktracker-frontend-54847d67b7-r7lqp   1/1     Running
pod/tasktracker-smoke-test-j4sh6            0/1     Completed
service/tasktracker-frontend   NodePort    10.96.242.110   <none>   8080:30081/TCP
$ kubectl logs job/tasktracker-smoke-test -n dso202-staging | tail -1
smoke test passed on attempt 1
$ argocd app history tasktracker-staging
ID      DATE                           REVISION
0       2026-12-04 00:52:40 +0600 +06  v1.0.0 (9ad2f43)
```

Staging frontend through `kubectl port-forward -n dso202-staging svc/tasktracker-frontend 8081:8080` (and backend on 8083): [`screenshots/24.png`](screenshots/24.png).

**Observation on the root's health.** The brief expected the root not to be `Healthy` while staging was never synchronised. In this installation the root reported `Healthy` both before and after. Argo CD's health aggregation does not let a child Application whose own health is `Missing` (never deployed) degrade its parent, so the restored Lua health check passes `Progressing`/`Degraded` upwards but `Missing` does not change the root. The gate itself worked: staging stayed `OutOfSync`/`Missing` and nothing was created in `dso202-staging` until the manual sync.

## Task 6

### 6.1 Account and password (steps 1–2)

```text
$ argocd account list
NAME      ENABLED  CAPABILITIES
admin     true     login
reviewer  true     login
$ argocd account update-password --account reviewer
```

Two attempts failed before it succeeded, each with a clear server-side message: `current password does not match` (wrong admin password typed; retrieved again with `argocd admin initial-password -n argocd`) and `new password does not match the following expression: ^.{8,32}$` (Argo CD requires 8–32 characters).

### 6.2 Permissions of the reviewer before the logs rule (step 3)

Screenshot: [`screenshots/25.png`](screenshots/25.png); UI in a private window: [`screenshots/26.png`](screenshots/26.png)

```text
$ argocd login localhost:8080 --username reviewer --insecure --name reviewer
'reviewer:login' logged in successfully
Context 'reviewer' updated
$ argocd --argocd-context reviewer app list
NAME                        CLUSTER                         NAMESPACE       PROJECT  STATUS  HEALTH   SYNCPOLICY  ...  TARGET
argocd/tasktracker-dev      https://kubernetes.default.svc  dso202-dev      dso202   Synced  Healthy  Auto-Prune  ...  main
argocd/tasktracker-staging  https://kubernetes.default.svc  dso202-staging  dso202   Synced  Healthy  Manual      ...  v1.0.0
$ argocd --argocd-context reviewer account can-i get applications 'dso202/*'
yes
$ argocd --argocd-context reviewer account can-i sync applications 'dso202/*'
no
$ argocd --argocd-context reviewer account can-i get logs 'dso202/*'
no
$ argocd --argocd-context reviewer proj get platform
{"level":"fatal","msg":"rpc error: code = PermissionDenied desc = permission denied: projects, get, platform, sub: reviewer, ..."}
```

The reviewer sees only the two `dso202` Applications (not `root`, `sealed-secrets` or `platform-*`), may read but not sync, may not read logs, and is denied the `platform` project — exactly the policy in `bootstrap/argocd/argocd-rbac-cm-patch.yaml` with `policy.default: ""`.

In the private browser window as `reviewer`, the panel of the backend Deployment offered only **SUMMARY** and **EVENTS** — no LOGS tab ([`screenshots/26.png`](screenshots/26.png)).

### 6.3 Logs granted by one committed rule (step 4)

In `bootstrap/argocd/argocd-rbac-cm-patch.yaml` the line `p, reviewer, logs, get, dso202/*, allow` was uncommented and committed (`21a105f`). This ConfigMap belongs to the hand-applied bootstrap layer, not to the root Application, so the commit alone changes nothing; the bootstrap layer was re-applied:

Screenshot: [`screenshots/27.png`](screenshots/27.png)

```text
$ kubectl apply -k bootstrap/argocd --server-side --force-conflicts
$ kubectl get cm argocd-rbac-cm -n argocd -o jsonpath='{.data.policy\.csv}' | grep '^ *p,'
    p, reviewer, applications, get, dso202/*, allow
    p, reviewer, projects, get, dso202, allow
    p, reviewer, logs, get, dso202/*, allow
$ argocd --argocd-context reviewer account can-i get logs 'dso202/*'
yes
```

(The API server was restarted with `kubectl rollout restart deployment argocd-server -n argocd`, which ended the port-forward; it was started again.)

**Finding: the UI still showed no LOGS tab.** The API resource tree explained why:

```text
GET /api/v1/applications/sealed-secrets/resource-tree   -> kinds: ..., Deployment, ReplicaSet, Pod, ...
GET /api/v1/applications/tasktracker-dev/resource-tree  -> kinds: Service, Deployment, ConfigMap, PersistentVolumeClaim, Job
```

Argo CD hides child objects whose kind the Application's project does not permit. The `dso202` whitelist named only the kinds the chart renders, so the ReplicaSets and Pods created by the Deployment controller were filtered out, and the UI's log viewer has no Pod to read from. `ReplicaSet` and `Pod` were added to `argocd/projects/dso202.yaml` with a comment and delivered by the root Application from Git. Afterwards the reviewer's LOGS tab shows the backend output ([`screenshots/28.png`](screenshots/28.png)):

```text
[db] connected
[server] listening on :8080
```

Trade-off: the project could now also deploy a bare Pod or ReplicaSet from the chart; both are namespaced and still confined to `dso202-dev`/`dso202-staging`, and no cluster-scoped, quota or RBAC kind was added.

## Task 7

## Task 8

Each drill: prediction written **before** running anything, the commands, the observation, and whether the prediction held.

### Drill 1 — drift in dev is reverted

**Prediction:** scaling the dev backend to 3 by hand will be undone within seconds, because `tasktracker-dev` has `selfHeal: true` and Git says 1 replica.

Screenshot: [`screenshots/29.png`](screenshots/29.png)

```text
$ kubectl get deployment tasktracker-backend -n dso202-dev -w      # started first
$ kubectl scale deployment/tasktracker-backend -n dso202-dev --replicas=3
deployment.apps/tasktracker-backend scaled
# watch: replicas went towards 3, then straight back to 1 (1/1)
```

**Result:** prediction held. Argo CD detected the live `replicas: 3` ≠ Git `replicas: 1` and re-applied Git within seconds — principle 4 (continuously reconciled), setting `selfHeal: true`.

### Drill 2 — drift in staging is reported, not reverted

**Prediction:** scaling the staging backend to 2 will stay at 2; Argo CD will only report `OutOfSync`, because staging has no `automated` block; a manual sync restores 1.

Screenshots: [`screenshots/30.png`](screenshots/30.png) (drift reported), [`screenshots/31.png`](screenshots/31.png) (restored)

```text
$ kubectl scale deployment/tasktracker-backend -n dso202-staging --replicas=2
deployment.apps/tasktracker-backend scaled
$ sleep 20; kubectl get deployment tasktracker-backend -n dso202-staging
NAME                  READY   UP-TO-DATE   AVAILABLE   AGE
tasktracker-backend   2/2     2            2           84m
$ argocd app get tasktracker-staging
Sync Policy:        Manual
Sync Status:        OutOfSync from v1.0.0 (9ad2f43)
Health Status:      Healthy
$ argocd app diff tasktracker-staging
===== apps/Deployment dso202-staging/tasktracker-backend ======
157c157
<   replicas: 2
---
>   replicas: 1
$ argocd app sync tasktracker-staging
$ kubectl get deployment tasktracker-backend -n dso202-staging
NAME                  READY   UP-TO-DATE   AVAILABLE   AGE
tasktracker-backend   1/1     1            1           95m
```

**Result:** prediction held. Detection is continuous in both environments, but only an Application with automated sync acts on it; staging's manual policy is the approval gate, so the drift stayed until a person synchronised.

### Drill 3 — removing a file prunes the object

**Prediction:** after `prune-drill.yaml` is removed from Git, Argo CD deletes the ConfigMap because `platform-dev` has `prune: true`; the namespace would survive the removal of its own file because it carries `argocd.argoproj.io/sync-options: Prune=false`.

Screenshots: [`screenshots/32.png`](screenshots/32.png) (created), [`screenshots/33.png`](screenshots/33.png) (pruned)

```text
$ git add platform/dev/prune-drill.yaml && git commit -m "... add prune-drill ConfigMap" && git push   # 89926f7
$ kubectl get configmap prune-drill -n dso202-dev
NAME          DATA   AGE
prune-drill   1      ...
$ git rm platform/dev/prune-drill.yaml && git commit -m "... remove prune-drill ConfigMap (expect prune)" && git push   # e9e182c
$ kubectl get configmap prune-drill -n dso202-dev
Error from server (NotFound): configmaps "prune-drill" not found
```

**Result:** prediction held — setting `prune: true`. The `Prune=false` protection on `platform/dev/namespace.yaml` was not tested (as the brief requires): if that file were deleted, Argo CD would report the namespace as extraneous but never delete it, so the workloads and data inside could not be wiped by an accidental file removal.

### Drill 4 — the project rejects a kind it does not permit

**Prediction:** the sync of `tasktracker-dev` will be refused because `ResourceQuota` is not in the `dso202` whitelist; staging is unaffected because it reads the chart from tag `v1.0.0`, which does not contain the new template.

Screenshots: [`screenshots/34.png`](screenshots/34.png) (rejected), [`screenshots/35.png`](screenshots/35.png) (restored)

```text
$ git add charts/tasktracker/templates/drill-quota.yaml && git commit -m "... add a ResourceQuota to the chart" && git push   # a25c971
$ argocd app get tasktracker-dev
Sync Status:        OutOfSync from main (a25c971)
Message:            one or more synchronization tasks are not valid: resource :ResourceQuota is not permitted in project dso202. Retrying attempt #3 ...
$ kubectl get resourcequota -n dso202-dev
NAME           REQUEST                                     ...
dso202-quota   pods: 3/10, requests.cpu: 250m/2, ...       # only the platform's quota; no drill-quota
$ git revert --no-edit a25c971 && git push   # 511e306
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy
```

**Result:** prediction held. The AppProject is enforced at sync time, whoever commits: the workload chart cannot create a quota (or a Role, Namespace, ...) and so cannot loosen its own limits. Staging stayed `Synced`/`Healthy` throughout because its revision is the immutable tag `v1.0.0`; a change on `main` cannot reach it without a promotion. Recovery was a `git revert`, which keeps both the faulty commit and its undo in history.

## Task 9

*Order note:* Task 9 was performed before Task 7 because the release images `sarojsanyasi/dso202-{frontend,backend}:1.1` were not yet published on Docker Hub (only `1.0` was listed). Everything Task 7 needs is in Git, so it runs unchanged on the rebuilt cluster.

### 9.1 Before (step 1)

Screenshot: [`screenshots/37.png`](screenshots/37.png)

```text
$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ~/dso202-keys/sealing-key.backup.yaml
$ chmod 600 ~/dso202-keys/sealing-key.backup.yaml
$ ls -l ~/dso202-keys/
-rw-------  1 yontenkinleytenzin  staff  7088  4 Dec 02:33 sealing-key.backup.yaml
$ kubectl get applications -n argocd        # all six Synced / Healthy, staging at v1.0.0
```

### 9.2 Destroy and recreate (step 2)

Screenshot: [`screenshots/38.png`](screenshots/38.png)

```text
$ date
Fri  4 Dec 2026 02:34:39 +06
$ kind delete cluster --name dso202-gitops
Deleted nodes: ["dso202-gitops-control-plane" "dso202-gitops-worker2" "dso202-gitops-worker"]
$ kind create cluster --name dso202-gitops --config cluster/kind-cluster.yaml
Set kubectl context to "kind-dso202-gitops"
$ kubectl get nodes          # three nodes, Ready after ~30 s
$ kubectl get ns             # default, kube-*, local-path-storage only — no Argo CD, no application
```

### 9.3 Restore the key before the controller exists (step 3)

Screenshot: [`screenshots/39.png`](screenshots/39.png)

```text
$ kubectl create namespace sealed-secrets
$ grep -v -E '^\s+(resourceVersion|uid|creationTimestamp):' ~/dso202-keys/sealing-key.backup.yaml | kubectl apply -f -
$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key
NAME                      TYPE                DATA   AGE
sealed-secrets-key...     kubernetes.io/tls   2      ...
```

(The server-set fields are stripped in the pipe, so the documented `resourceVersion`/`uid` error does not occur and the backup file itself is not edited or displayed.)

### 9.4 The same two bootstrap steps, then wave order (steps 4–5)

Screenshot: [`screenshots/40.png`](screenshots/40.png)

```text
$ kubectl apply -k bootstrap/argocd --server-side --force-conflicts
$ kubectl wait --for=condition=Available deployment --all -n argocd --timeout=900s
$ kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=900s
$ kubectl apply -f bootstrap/root
$ kubectl get applications -n argocd -w
# root -> dso202 project (wave -3) -> sealed-secrets Healthy (-2) -> platform-dev / platform-staging Healthy (-1) -> tasktracker-dev Healthy (0)
$ kubectl get sealedsecret -A                       # 02:47
NAMESPACE        NAME                      STATUS   SYNCED   AGE
dso202-dev       tasktracker-credentials            True     8m23s
dso202-staging   tasktracker-credentials            True     8m23s
$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key --no-headers | wc -l
       1
$ kubectl get pods -n dso202-dev                    # 02:47
tasktracker-backend-7c9bbf44fd-znc2t    1/1     Running     0          7m48s
tasktracker-db-55d76cc754-wxzg8         1/1     Running     0          8m20s
tasktracker-frontend-84cc69686c-j75n5   1/1     Running     0          7m19s
tasktracker-smoke-test-vkvdl            0/1     Completed   0          6m52s
```

The platform Applications became Healthy only because the SealedSecrets were decrypted (`SYNCED True`), and there is exactly **one** sealing key: the controller adopted the restored key instead of generating a new one. This proves the restore.

### 9.5 Sign-in, staging gate, verification (steps 6–7)

Screenshots: [`screenshots/41.png`](screenshots/41.png) (all Applications), [`screenshots/42.png`](screenshots/42.png) (task created in dev), [`screenshots/43.png`](screenshots/43.png) (task created in staging)

```text
$ argocd admin initial-password -n argocd          # new installation -> new password (not recorded)
$ argocd login localhost:8080 --username admin --insecure
$ argocd app sync tasktracker-staging
$ kubectl get applications -n argocd
NAME                  SYNC STATUS   HEALTH STATUS
platform-dev          Synced        Healthy
platform-staging      Synced        Healthy
root                  Synced        Healthy
sealed-secrets        Synced        Healthy
tasktracker-dev       Synced        Healthy
tasktracker-staging   Synced        Healthy
$ argocd app get tasktracker-staging | grep -E 'Target|Sync Status|Health Status'
  Target:           v1.0.0
Sync Status:        Synced to v1.0.0 (9ad2f43)
Health Status:      Healthy
$ kubectl logs job/tasktracker-smoke-test -n dso202-dev | tail -1
smoke test passed on attempt 1
$ kubectl logs job/tasktracker-smoke-test -n dso202-staging | tail -1
smoke test passed on attempt 1
$ date
Fri  4 Dec 2026 02:58 +06
```

*Mistake and fix:* the first `argocd login` failed (`Invalid username or password`) because all commands were pasted at once and the password prompt consumed the next pasted line; logging in on its own (the new password begins with `-`) worked.

Staging is at the same tag as before the rebuild (`v1.0.0`). The database contents were not restored (application data is not in Git), so the dev and staging lists started from the seed data; one task was created in each environment to show that the databases work.

**Elapsed time:** `kind create cluster` started at **02:34:39**; the dev frontend was Running and the dev smoke test had passed at about **02:40–02:41** — roughly **6 minutes** to a working dev frontend from an empty cluster. Including the manual staging gate and the sign-in mistake, all six Applications were `Synced`/`Healthy` at **02:58**.

### 9.6 Fresh backup from the rebuilt cluster (step 8)

```text
$ kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ~/dso202-keys/sealing-key.backup.yaml
$ chmod 600 ~/dso202-keys/sealing-key.backup.yaml
$ ls -l ~/dso202-keys/
```

## Task 10 (bonus) — chart and values from separate sources

Screenshot: [`screenshots/36.png`](screenshots/36.png)

`argocd/applications/tasktracker-dev.yaml` now uses `sources:` (which replaces `source:`): source 1 is the chart, source 2 has no `path` and only `ref: values`, so the values file is addressed as `$values/...` **relative to the repository root**. Committed in `1a78e82` and delivered by the root Application.

```text
$ argocd app get tasktracker-dev
Sources:
- Repo:             https://github.com/Kinleyjigs/DSO202_practicals.git
  Target:           main
  Path:             Assignments/Assignment-4/charts/tasktracker
  Helm Values:      $values/Assignments/Assignment-4/environments/dev/values.yaml
- Repo:             https://github.com/Kinleyjigs/DSO202_practicals.git
  Target:           main
  Ref:              values
Sync Policy:        Automated (Prune)
Sync Status:        Synced to main
Health Status:      Healthy
```

**When separating the sources is useful.** A platform team publishes the chart and pins it to a reviewed release (for example `targetRevision: v1.2.0`, or a chart version in a Helm repository), while each application team keeps its environment values in its own configuration repository that follows `main`. Teams can then change replicas, image tags or feature settings without being able to modify templates, and a chart upgrade is a single deliberate `targetRevision` change that is tested in dev before the same pinned chart is used everywhere. It also keeps the large application-source repository out of the deployment path: Argo CD would only need to clone the small configuration repository for frequent value changes.
