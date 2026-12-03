<!--
=====================================================================
File        : README.md
Assignment  : DSO202 Assignment 4
Purpose     : What this repository is, the pinned versions, how to build the
              whole environment from an empty machine, cleanup, how
              credentials are handled, and the written answers Q1-Q6.
=====================================================================
-->
# DSO202 Assignment 4 — GitOps Delivery of the Task Tracker with Argo CD

## 1. Purpose

This directory is the **desired state** of the Task Tracker (PostgreSQL, Node.js backend, nginx frontend) from Assignments 1–3, delivered to a kind cluster by **Argo CD**. After a two-step bootstrap nobody runs `kubectl apply` for the application: Argo CD polls Git every 60 s and makes the cluster match it.

- **dev** (`dso202-dev`) follows branch `main` with automated sync, prune and self-heal.
- **staging** (`dso202-staging`) is pinned to a Git **tag** and changes only when a person syncs it.
- Credentials are in Git only as **SealedSecrets**; the one key that can decrypt them is backed up outside Git.

**Repository.** The assignment lives in the module repository
`https://github.com/Kinleyjigs/DSO202_practicals.git` under `Assignments/Assignment-4/` (the link already submitted for the module). Every Application and AppProject uses exactly that URL, and every Git path is prefixed with `Assignments/Assignment-4/`. Command output for every task is in [`docs/evidence.md`](docs/evidence.md); screenshots are in [`docs/screenshots/`](docs/screenshots/).

## 2. Pinned versions (section 3.1)

| Component | Version | Where it is pinned |
|---|---|---|
| Argo CD | **v3.5.6** | `bootstrap/argocd/kustomization.yaml` (install.yaml URL by tag) |
| `argocd` CLI | **v3.5.6** | downloaded from the v3.5.6 release page |
| Sealed Secrets Helm chart | **2.20.0** | `argocd/applications/sealed-secrets.yaml` → `targetRevision` |
| Sealed Secrets controller | **0.40.0** | installed by chart 2.20.0 |
| `kubeseal` CLI | **v0.40.0** | downloaded from the v0.40.0 release page |
| kind / node image / kubectl | kind v0.32.0, `kindest/node:v1.36.1@sha256:3489c7…`, kubectl v1.36.3 | `cluster/kind-cluster.yaml` (Practical 1) |
| Helm | v4.3.0 | as in Assignment 3 |
| Application images | `sarojsanyasi/dso202-{db,backend,frontend}` **1.0** (Task 7: **1.1** for frontend/backend) | `environments/<env>/values.yaml` |
| Smoke-test image | `busybox:1.37` | `charts/tasktracker/templates/smoke-test-job.yaml` |

`latest`, `stable`, `master` and `HEAD` are not used as a version anywhere; `values.schema.json` rejects them as image tags.

## 3. Layout

```text
Assignment-4/
├── .gitignore                    keeps keys and plaintext secrets out (first commit)
├── cluster/kind-cluster.yaml     1 control plane + 2 workers, host port 30080 mapped
├── bootstrap/                    applied BY HAND, once per cluster
│   ├── argocd/                   Argo CD v3.5.6 + local settings (Kustomize)
│   │   ├── namespace.yaml, kustomization.yaml
│   │   ├── argocd-cm-patch.yaml          polling 60s, reviewer account, Application health
│   │   ├── argocd-rbac-cm-patch.yaml     reviewer: read dso202 apps + logs
│   │   ├── argocd-cmd-params-cm-patch.yaml   longer repo-server timeouts (slow link)
│   │   └── argocd-repo-server-patch.yaml     git exec timeout 60m, HTTP/1.1
│   └── root/                     platform AppProject + root Application
├── argocd/                       watched by the root Application (app of apps)
│   ├── projects/dso202.yaml      least-privilege workload project
│   └── applications/             sealed-secrets, platform-{dev,staging}, tasktracker-{dev,staging}
├── platform/{dev,staging}/       namespace, quota + limits, Role/RoleBinding, SealedSecret
├── charts/tasktracker/           Assignment 3 chart reworked to the chart contract C1–C11
├── environments/{dev,staging}/values.yaml   everything that differs per environment
└── docs/evidence.md, docs/screenshots/
```

Sync waves in the root: `dso202` project **-3** → `sealed-secrets` **-2** → `platform-*` **-1** → `tasktracker-*` **0**. Inside the chart: database **0** → backend **1** → frontend **2** → PostSync smoke-test Job.

## 4. Build everything from an empty machine (as practised in Task 9)

Prerequisites: Docker (≥ 6 GB recommended), kind, kubectl, Helm, git, and the pinned CLIs:

```bash
curl -L -o argocd https://github.com/argoproj/argo-cd/releases/download/v3.5.6/argocd-darwin-arm64
curl -L -o kubeseal.tgz https://github.com/bitnami-labs/sealed-secrets/releases/download/v0.40.0/kubeseal-0.40.0-darwin-arm64.tar.gz
tar -xzf kubeseal.tgz kubeseal
install -m 755 argocd kubeseal /opt/homebrew/bin/ && rm argocd kubeseal kubeseal.tgz
```

Then, from `Assignments/Assignment-4/`:

```bash
# 1. Cluster
kind create cluster --name dso202-gitops --config cluster/kind-cluster.yaml

# 2. Restore the sealing key BEFORE the controller exists (backup kept outside Git)
kubectl create namespace sealed-secrets
kubectl apply -f ~/dso202-keys/sealing-key.backup.yaml

# 3. Bootstrap Argo CD (server-side apply: the ApplicationSet CRD is too large for client-side)
kubectl apply -k bootstrap/argocd --server-side --force-conflicts
kubectl wait --for=condition=Available deployment --all -n argocd --timeout=600s
kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=600s

# 4. Bootstrap the root (the only hand-made Argo CD objects)
kubectl apply -f bootstrap/root
kubectl get applications -n argocd -w        # waves -3, -2, -1, 0 become Healthy

# 5. Sign in and open the gate for staging (manual by design)
kubectl port-forward svc/argocd-server -n argocd 8080:443     # separate terminal
argocd admin initial-password -n argocd
argocd login localhost:8080 --username admin --insecure
argocd app sync tasktracker-staging

# 6. Use it
#   dev:     http://localhost:30080   (+ kubectl port-forward -n dso202-dev svc/tasktracker-backend 8082:8080)
#   staging: kubectl port-forward -n dso202-staging svc/tasktracker-frontend 8081:8080
#            kubectl port-forward -n dso202-staging svc/tasktracker-backend 8083:8080   -> http://localhost:8081

# 7. Take a fresh backup of the sealing key from the rebuilt cluster
kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ~/dso202-keys/sealing-key.backup.yaml
chmod 600 ~/dso202-keys/sealing-key.backup.yaml
```

The first clone of the module repository is ~35 MB; on a slow connection it can take several minutes (see `docs/evidence.md` 3.3). Later fetches are incremental.

## 5. Cleanup

```bash
kind delete cluster --name dso202-gitops
# optional, only when the work is finished for good:
rm -i ~/dso202-keys/sealing-key.backup.yaml
```

Deleting the cluster removes everything that runs; Git and the key backup are what remain, and they are enough to rebuild (section 4). **Never** `kubectl delete application root` casually: its finalizer cascades and deletes every child Application and workload.

## 6. How credentials are handled

1. The plaintext input is typed in an editor into `secrets-plain/<env>.pass` / `<env>.env` (mode 600). `secrets-plain/` is in `.gitignore`, which was the **first commit**.
2. `kubectl create secret generic tasktracker-credentials --dry-run=client -o yaml | kubeseal --format yaml` encrypts it with the controller's **public** key; the plaintext Secret is never written to disk or sent to the API server.
3. Only `platform/<env>/tasktracker-credentials.sealed.yaml` is committed. Scope is *strict*: the name and namespace are part of the ciphertext, so each environment is sealed separately and the dev file cannot be decrypted in staging.
4. In the cluster, the controller decrypts it into the Secret `tasktracker-credentials`; the chart only references it (`existingSecret`) and never renders a Secret (C3).
5. The controller's private key is backed up to `~/dso202-keys/sealing-key.backup.yaml` (mode 600), **outside every repository** — not to `../dso202-keys`, which would sit inside the `DSO202_practicals` working tree.
6. Proof: `git log -p --all -S"<value>"` for every username and password prints nothing (`docs/evidence.md` 4.4). The plaintext inputs are deleted after sealing.
7. Each environment has its own DB user (`tt_dev_owner`, `tt_stg_owner`) and a different generated password; `DB_*` and `POSTGRES_*` are generated from one stored value so they cannot differ.

## 7. Written answers

### Q1 — Why is `platform` applied by hand while `dso202` is created by the root, and what if `dso202` could deploy into `argocd`?

The root Application must belong to a project, and that project must already exist when the root is created, so `platform` cannot be delivered by the root it governs — it is part of the bootstrap, like Argo CD itself. `platform` is also deliberately powerful (any cluster-scoped kind, may target `argocd`), so it is kept out of the Git path that the root reconciles: a commit under `argocd/` cannot widen it. `dso202`, by contrast, is an ordinary, narrow object; creating it from Git means its boundaries are versioned and reviewed like any other change (its row appears in `argocd app get root`, evidence 3.2). If `dso202` were allowed to deploy into `argocd`, any commit to the Task Tracker chart could create an `Application` or `AppProject` object there — for example an Application in the `platform` project pointing at any path — and thereby gain administrator capability over the whole cluster. That is why only `platform` may target `argocd`.

### Q2 — What does strict scope prevent; what is lost and what must be done if the sealing key is lost?

Strict scope binds the ciphertext to the Secret's **name and namespace**. Someone who can read the repository and create objects in another namespace cannot copy `platform/dev/tasktracker-credentials.sealed.yaml` into their own namespace (or rename it) to have the controller decrypt the dev password for them; a dev secret also cannot be replayed into staging. If the sealing key is lost (cluster deleted without a backup, or a backup older than a key renewal), **every SealedSecret in Git becomes permanently undecryptable** — the ciphertext is useless and the platform Applications go `Degraded` with `no key could decrypt secret`. Nothing in Git can recover it. The values must be re-obtained (or new passwords chosen, which also means resetting the database users), every environment must be **re-sealed** against the new controller's public key and committed, and a new key backup must be taken immediately. That is why the key is backed up before sealing and again after the rebuild.

### Q3 — Synced versus Healthy

*Synced* compares **desired with live configuration**: every object rendered from Git exists in the cluster with the same spec. *Healthy* describes whether those objects **work**: Deployments have their replicas available and Ready, Jobs succeeded, PVCs are bound. They are independent.

Example from this assignment (evidence 5.2): after the first sync of `tasktracker-dev` every manifest had been applied, but the backend Pod stayed `0/1` because its `DB_PASSWORD` did not match the database (`28P01`, `password authentication failed for user "tt_dev_owner"`). The readiness probe on `/api/status` failed, so Argo CD reported the backend Deployment as Progressing/Degraded while its spec matched Git exactly; wave 2 (frontend) and the smoke test were never started. The same state can be provoked deliberately by committing an image tag that starts but cannot become Ready (Task 7: `Synced`, then `Degraded` after `progressDeadlineSeconds: 120`).

### Q4 — Argo CD RBAC versus Kubernetes RBAC; what changes with SSO

| | Argo CD RBAC | Kubernetes RBAC (Assignment 2, `platform/<env>/rbac.yaml`) |
|---|---|---|
| Controls | what a user may do **through Argo CD** (UI, CLI, API): see, sync, delete Applications and projects, read logs, exec | what an identity may do **against the Kubernetes API** (kubectl, controllers): verbs on resources in a namespace or cluster-wide |
| Subjects | Argo CD local accounts (`admin`, `reviewer`) or SSO users/groups | Users, Groups, ServiceAccounts presented to the API server |
| Configured in | `argocd-cm` (accounts) and `argocd-rbac-cm` (`policy.csv`, `policy.default`) — here `bootstrap/argocd/*-patch.yaml` | `Role`/`ClusterRole` + `RoleBinding`/`ClusterRoleBinding` objects |

The two are independent: the reviewer can read logs in Argo CD without any Kubernetes credentials, because the Argo CD server reads them with its own ServiceAccount. With SSO (Dex or OIDC configured in `argocd-cm`), the local `accounts.reviewer` would be removed and `policy.csv` would grant roles to the **identity provider's groups** instead of named local accounts, e.g. `p, role:dso202-viewer, applications, get, dso202/*, allow`, `p, role:dso202-viewer, logs, get, dso202/*, allow` and `g, dso202-reviewers, role:dso202-viewer` (often with `scopes: '[groups]'`). Membership is then managed in the identity provider, not in Argo CD.

### Q5 — Why is `argocd app rollback` refused, what is the GitOps equivalent, and why `git revert`?

`tasktracker-dev` has automated sync. A rollback would put the cluster back on an older revision while Git still says `main` contains the newer one, and the next reconciliation (within ~60 s, or immediately with self-heal) would re-apply Git and undo the rollback; Argo CD therefore refuses rollback for applications with automated sync. The GitOps equivalent is to **change Git**: `git revert <bad-commit>` on a branch, merged through a pull request; Argo CD then deploys the reverted state because it *is* the desired state. `git revert` is preferred to deleting the commit (reset/force-push) because the history stays complete and immutable — principle 2: it records what was released, when, and how it was undone; it needs no force-push that would break other clones, tags and the tracked revisions in `argocd app history`; and it is itself reviewable. The same technique was used in Task 8, drill 4 (`511e306` reverts `a25c971`).

### Q6 — (a) One repository: advantages and disadvantages; (b) what is not under GitOps control

**(a)** Advantages for this project: (1) one place and one history — a chart change and the values change that needs it land in the same commit and the same tag (`v1.0.0` pins both for staging), so promotion is one `targetRevision` edit; (2) simple access and review — one public URL in every project, one clone, one pull request list for the assessor. Disadvantages: (1) every commit (screenshots, docs, the chart) is a potential deployment trigger and all of it is cloned by Argo CD — here the module repository is ~35 MB and its first clone failed repeatedly on a slow link (evidence 3.3); (2) no separation of duties — whoever can push chart changes can also change environment configuration and the Argo CD objects in `argocd/`, and history/permissions cannot be scoped per concern (Argo CD's best practice is to keep config separate from application source for exactly this reason).

**(b)** Not under GitOps control after the rebuild:

| Item | How a production team usually handles it |
|---|---|
| Bootstrap layer (`bootstrap/argocd`, Argo CD itself and its ConfigMaps, e.g. the Task 6 RBAC rule) | Argo CD manages itself through an Application pointing at its own Kustomize/Helm config, or a cluster-provisioning tool (Terraform, Cluster API) installs it. |
| The root Application and the `platform` project | Created once by the provisioning pipeline/IaC that builds the cluster, or by an ApplicationSet in a central management cluster. |
| The sealing key | Stored in a managed secret store/KMS (e.g. Vault, cloud secret manager) with automated backup and rotation, or replaced by an external-secrets operator so no decryption key lives only in the cluster. |
| Database contents | Regular backups (pg_dump / volume snapshots / Velero) with tested restores, or a managed database service; data is not desired state and does not belong in Git. |
| The kind cluster and Docker host | Infrastructure as code (Terraform, Cluster API, eksctl) with its own pipeline and state. |

## 8. Deviations from the brief (and why)

- **Repository:** the existing public module repository `DSO202_practicals` (subdirectory `Assignments/Assignment-4/`) instead of a separate `dso202-gitops` repository; paths in every Application are prefixed accordingly.
- **Key backup** in `~/dso202-keys/` instead of `../dso202-keys/` (which would be inside the repository working tree).
- **Extra bootstrap patches** (`argocd-cmd-params-cm-patch.yaml`, `argocd-repo-server-patch.yaml`): longer timeouts so the ~35 MB first clone can finish on a slow connection.
- **Whitelist:** `StatefulSet`/`ServiceAccount` removed (not rendered); `PersistentVolumeClaim` added (rendered); `ReplicaSet`/`Pod` added so the UI shows Pods and logs (evidence 6.3).
- **Smoke test resources** 50m/64Mi instead of 10m/16Mi to satisfy the Assignment 2 LimitRange minimum.
- **Role/RoleBinding:** Assignment 2 had none, so `platform/<env>/rbac.yaml` was written for this assignment.
- **Root health before the first staging sync** stayed `Healthy` (evidence 5.5).
