<!--
=====================================================================
File        : README.md
Assignment  : DSO202 Assignment 4
Purpose     : Report for Assignment 4: what this repository is, the pinned
              versions, how to rebuild everything, cleanup, how credentials
              are handled, the evidence (figures) for every task, the written
              answers Q1-Q6, problems faced and conclusion.
=====================================================================
-->
# DSO202 Assignment 4: GitOps Delivery of the Task Tracker with Argo CD

## Overview

In Assignments 1 to 3 the Task Tracker (frontend, backend, PostgreSQL) reached the cluster because **I ran a command** (`kubectl apply`, `kubectl apply -k`, `helm install`).

In this Assignment 4 I removed that step. **Argo CD** runs inside the cluster, reads the desired state from Git every 60 seconds and makes the cluster match it. After a two-step bootstrap I never ran `kubectl apply` for the application again: every change was a **commit**.

| | dev | staging |
|---|---|---|
| Namespace | `dso202-dev` | `dso202-staging` |
| Application | `tasktracker-dev` | `tasktracker-staging` |
| Follows | branch `main` | tag `v1.0.0` (never moves) |
| Sync | automated, prune + self-heal | **manual** (approval gate) |
| Frontend | NodePort 30080 → http://localhost:30080 | NodePort 30081 → `kubectl port-forward` to 8081 |
| Credentials | SealedSecret in `platform/dev/` | separate SealedSecret in `platform/staging/` |

**Repository.** Everything is in my module repository `https://github.com/Kinleyjigs/DSO202_practicals.git`, folder `Assignments/Assignment-4/`. Every Application uses exactly this URL and paths that start with `Assignments/Assignment-4/`. All command output is also recorded as text in [`docs/evidence.md`](docs/evidence.md).

---

## Pinned versions

| Component | Version | Pinned in |
|---|---|---|
| Argo CD | **v3.5.6** | `bootstrap/argocd/kustomization.yaml` (install.yaml URL by tag) |
| `argocd` CLI | **v3.5.6** | downloaded from the v3.5.6 release page |
| Sealed Secrets chart | **2.20.0** | `argocd/applications/sealed-secrets.yaml` |
| Sealed Secrets controller | **0.40.0** | installed by chart 2.20.0 |
| `kubeseal` CLI | **v0.40.0** | downloaded from the v0.40.0 release page |
| kind / node image / kubectl | v0.32.0 / `kindest/node:v1.36.1@sha256:3489c7…` / v1.36.3 | `cluster/kind-cluster.yaml` (from Practical 1) |
| Helm | v4.3.0 | as in Assignment 3 |
| App images | `sarojsanyasi/dso202-{db,backend,frontend}:1.0` | `environments/<env>/values.yaml` |
| Smoke-test image | `busybox:1.37` | `charts/tasktracker/templates/smoke-test-job.yaml` |

The words `latest`, `stable`, `master` and `HEAD` are not used as a version anywhere, and `values.schema.json` rejects them as image tags.

## Repository layout

```text
Assignment-4/
├── .gitignore                    keeps keys and plaintext secrets out (my first commit)
├── cluster/kind-cluster.yaml     1 control plane + 2 workers, host port 30080 mapped
├── bootstrap/                    applied BY HAND, once per cluster
│   ├── argocd/                   Argo CD v3.5.6 + my settings (Kustomize patches)
│   └── root/                     platform AppProject + root Application
├── argocd/                       watched by the root Application (app of apps)
│   ├── projects/dso202.yaml      least-privilege workload project
│   └── applications/             sealed-secrets, platform-dev/staging, tasktracker-dev/staging
├── platform/{dev,staging}/       namespace, quota + limits, Role/RoleBinding, SealedSecret
├── charts/tasktracker/           Assignment 3 chart reworked for GitOps (contract C1–C11)
├── environments/{dev,staging}/   values.yaml: only what differs per environment
└── docs/                         evidence.md and screenshots/
```

Sync waves in the root: `dso202` project **-3** → `sealed-secrets` **-2** → `platform-*` **-1** → `tasktracker-*` **0**. Inside the chart: database **0** → backend **1** → frontend **2** → PostSync smoke test.

---

# Task 1: Repository, chart contract and cluster

## 1. Tool check

![Tool check](docs/screenshots/1.png)

*Figure 1: All tools are present. `argocd` is v3.5.6 and `kubeseal` is 0.40.0, and the Sealed Secrets Helm repo lists the pinned chart **2.20.0** (app 0.40.0).*

I installed `argocd` and `kubeseal` from their GitHub release pages (not Homebrew) so the versions are exactly the pinned ones.

## 2. Chart contract

I copied my Assignment 3 chart to `charts/tasktracker/` and changed it to meet the contract:

| # | What I did |
|---|---|
| C1 | Each tier has its own `image.repository` and `image.tag` value; no tag is written in a template |
| C2 | Each tier has an `extraEnv` map, so a new backend variable is a values change only |
| C3 | I removed `secret.yaml`; Pods read the existing Secret named by `existingSecret: tasktracker-credentials` |
| C4 | Readiness probes on all tiers: `pg_isready`, `GET /api/status`, `GET /` |
| C5 | Sync waves: database `0`, backend `1`, frontend `2` |
| C6 | `progressDeadlineSeconds: 120` on backend and frontend |
| C7 | Requests and limits on every container (required by the schema) |
| C8 | I removed the quota/LimitRange template; they live in `platform/<env>/` now |
| C9 | No Ingress template |
| C10 | Frontend is a NodePort; 30080 in dev, 30081 in staging |
| C11 | `helm lint` and `helm template` pass for both environments |

![helm lint](docs/screenshots/2.png)

*Figure 2: `helm lint` passes for dev and staging, and the chart renders only ConfigMap, Deployment, PersistentVolumeClaim and Service. There is no Secret, Role or quota.*

## 3. Cluster

![Cluster create](docs/screenshots/3.png)

*Figure 3: I deleted my old `dso202` and `kind` clusters (the old one held port 30080) and created `dso202-gitops` from `cluster/kind-cluster.yaml`.*

![Nodes ready](docs/screenshots/4.png)

*Figure 4: All three nodes are Ready, and the control plane maps host port 30080.*

`.gitignore` was my **first** commit, before any other Assignment 4 file.

---

# Task 2: Install Argo CD declaratively

![Render check](docs/screenshots/5.png)

*Figure 5: Rendering `bootstrap/argocd` without applying it gives 6 Deployments and 1 StatefulSet. The images come from ghcr.io, public.ecr.aws and quay.io (`argocd:v3.5.6`), none from Docker Hub.*

I applied it with **server-side apply**, because the ApplicationSet CRD is too large for the annotation that normal `kubectl apply` writes.

![Argo CD pods](docs/screenshots/6.png)

*Figure 6: Seven Argo CD Pods are Running and the three CRDs (applications, applicationsets, appprojects) exist.*

![Settings applied](docs/screenshots/7.png)

*Figure 7: My three `argocd-cm` settings are applied: polling `60s` with `10s` jitter, the `reviewer` account, and the restored Application health check. Client and server are both v3.5.6.*

![Argo CD UI](docs/screenshots/8.png)

*Figure 8: The Argo CD UI after I signed in as `admin` through `kubectl port-forward svc/argocd-server -n argocd 8080:443`.*

---

# Task 3: AppProjects and the root Application

I created two projects:
- **`platform`**: broad and applied by hand. It owns the root and the platform objects, and is the only project allowed to target `argocd`.
- **`dso202`**: the workload project, created **by the root from Git**. It allows only the two app namespaces and only the kinds the chart renders. I removed `StatefulSet` and `ServiceAccount` from the brief's list (my chart renders neither) and added `PersistentVolumeClaim`. The chart renders the database PVC itself, so the project must allow it.

![Root and projects](docs/screenshots/9.png)

*Figure 9: The `platform` and `dso202` projects exist, the root is Synced and Healthy, and `dso202` appears in the root's resource list ("appproject.argoproj.io/dso202 created"). This proves the root created it, not me.*

![Root tree](docs/screenshots/10.png)

*Figure 10: The root's resource tree in the UI: `root` → `dso202` (AppProject) and `sealed-secrets` (Application).*

The root first stayed `Unknown` for a long time. That problem is described in [Problems faced](#problems-faced).

---

# Task 4: Platform layer and Sealed Secrets

## 1. Controller from Git

![Sealed Secrets controller](docs/screenshots/11.png)

*Figure 11: I only committed `argocd/applications/sealed-secrets.yaml`. The root created the Application, which installed chart 2.20.0, and the controller Pod and the `sealedsecrets.bitnami.com` CRD exist.*

## 2. Key backup and sealing

![Sealing](docs/screenshots/12.png)

*Figure 12: The sealing key is backed up to `~/dso202-keys/` with mode `600`. Both environments are sealed separately for their own namespace, and `secrets-plain/` is ignored by Git (`!!`).*

I stored the key backup in my home folder, **outside every repository**. The brief's `../dso202-keys` would have been inside my `DSO202_practicals` working tree.

## 3. Platform delivered from Git

![Platform apps](docs/screenshots/13.png)

*Figure 13: `platform-dev` and `platform-staging` are Synced and Healthy, both namespaces exist, and the SealedSecret is decrypted (`SYNCED True`). The Secret shows only key names and byte sizes, and the quota and LimitRange are delivered from Git.*

## 4. No plaintext in Git

![History search](docs/screenshots/14.png)

*Figure 14: I searched the whole history (`git log -p --all -S`) for every username and password. Each value is read from the ignored file, so it never appears on screen, and every search prints nothing.*

---

# Task 5: Deliver the workloads to dev and staging

I added the PostSync smoke test (Listing 13), tagged the commit **`v1.0.0`**, and then added the two Applications.

![Wave order](docs/screenshots/15.png)

*Figure 15: The waves in action. The database became `1/1` first, the backend was created only after that, the frontend only after the backend, and finally the smoke-test Job ran and `Completed`.*

![Applications](docs/screenshots/16.png)

*Figure 16: `tasktracker-dev` is Synced and Healthy, while `tasktracker-staging` stays `OutOfSync`/`Missing` because nobody has synced it yet.*

![Smoke test](docs/screenshots/17.png)

*Figure 17: The smoke-test Job is `Complete`. Its log shows the task list from `/api/tasks` (which goes through backend → Service → database) and "smoke test passed on attempt 1".*

## CRUD in dev

![Create](docs/screenshots/18.png)

*Figure 18: I created a task at http://localhost:30080, and the header says BACKEND + DB ONLINE.*

![Update](docs/screenshots/19.png)

*Figure 19: I updated the task to **done**.*

![Delete](docs/screenshots/20.png)

*Figure 20: I deleted the task.*

![Dev tree](docs/screenshots/21.png)

*Figure 21: The `tasktracker-dev` resource tree in Argo CD.*

## Staging (manual gate)

![Before sync](docs/screenshots/22.png)

*Figure 22: Before the first sync, staging is `OutOfSync`/`Missing` and every resource is `Missing`, but the root still shows Healthy (see the note below).*

![After sync](docs/screenshots/23.png)

*Figure 23: After `argocd app sync tasktracker-staging`, staging is `Synced to v1.0.0` and Healthy.*

![Staging app](docs/screenshots/24.png)

*Figure 24: The staging frontend through `kubectl port-forward` on port 8081.*

**Note on the root.** The brief expected the root not to be Healthy before staging was synced. In my installation it stayed Healthy, because Argo CD does not let a child Application whose health is `Missing` (never deployed) lower its parent's health. The gate itself worked: nothing was created in `dso202-staging` until I synced.

---

# Task 6: Access control for Argo CD users

![Reviewer CLI](docs/screenshots/25.png)

*Figure 25: Signed in as `reviewer` under its own context. It sees only the two `dso202` Applications; `can-i get applications` is **yes**, `sync` is **no**, and `get logs` is **no**. Reading the `platform` project gives PermissionDenied.*

![Reviewer UI no logs](docs/screenshots/26.png)

*Figure 26: In a private window as `reviewer`, the backend panel has only SUMMARY and EVENTS, with no logs.*

![Sync refused](docs/screenshots/26b.png)

*Figure 26b: As `reviewer`, the sync is refused.*

Then I enabled **one** rule in `bootstrap/argocd/argocd-rbac-cm-patch.yaml`: `p, reviewer, logs, get, dso202/*, allow`. This ConfigMap is part of the hand-applied bootstrap layer, so I committed it **and** re-applied the bootstrap by hand.

![can-i logs yes](docs/screenshots/27.png)

*Figure 27: After the commit and the re-apply, `can-i get logs` is **yes**.*

![Reviewer logs](docs/screenshots/28.png)

*Figure 28: The reviewer can now read the backend logs (`[db] connected`, `[server] listening on :8080`).*

The LOGS tab first did not appear even after the rule was added; that is explained in [Problems faced](#problems-faced).

---

# Task 7: A release, a faulty release, and recovery

**Not completed yet.** This task needs the release images `sarojsanyasi/dso202-frontend:1.1` and `sarojsanyasi/dso202-backend:1.1` issued by the module tutor. When I checked Docker Hub, both repositories listed **only `1.0`**. The brief does not allow building or substituting my own images, so I could not start the release. Everything Task 7 needs is already in place:
- image tags are values (C1);
- extra backend variables are values (C2), for the fix-forward;
- `progressDeadlineSeconds: 120` (C6);
- staging is pinned to a tag behind a manual sync.

The release can be done as soon as the images are published.

---

# Task 8: Drift, pruning and project guardrails

For each drill I wrote my prediction **before** running anything.

## Drill 1: drift in dev is reverted

**Prediction:** scaling the dev backend to 3 by hand will be undone within seconds, because dev has `selfHeal: true`.

![Drill 1](docs/screenshots/29.png)

*Figure 29: I scaled to 3 and it went straight back to 1. The **prediction held** (principle 4 and `selfHeal`).*

## Drill 2: drift in staging is reported, not reverted

**Prediction:** staging will stay at 2 and only show `OutOfSync`, because it has no automated sync.

![Drill 2](docs/screenshots/30.png)

*Figure 30: Staging stayed at 2/2 and shows `OutOfSync`; the diff shows live `replicas: 2` against Git `1`.*

![Drill 2 restored](docs/screenshots/31.png)

*Figure 31: After a manual `argocd app sync` it is back to 1/1. The **prediction held**: detection is continuous, but only automated sync acts on it.*

## Drill 3: removing a file prunes the object

**Prediction:** when `prune-drill.yaml` is removed from Git, the ConfigMap is deleted, because `platform-dev` has `prune: true`.

![Drill 3 added](docs/screenshots/32.png)

*Figure 32: The ConfigMap exists after the file was committed.*

![Drill 3 pruned](docs/screenshots/33.png)

*Figure 33: After `git rm`, commit and push, the ConfigMap is `NotFound`. The **prediction held**.*

The namespace file carries `Prune=false`, so deleting **that** file would not delete the namespace and everything in it. As the brief says, I explained this but did not test it.

## Drill 4: the project rejects a kind it does not permit

**Prediction:** a ResourceQuota in the chart will be refused because the `dso202` project does not allow that kind. Staging will be unaffected because it reads tag `v1.0.0`.

![Drill 4](docs/screenshots/34.png)

*Figure 34: The sync is refused with `resource :ResourceQuota is not permitted in project dso202`, while staging stays Synced and Healthy.*

![Drill 4 reverted](docs/screenshots/35.png)

*Figure 35: After `git revert` of the drill commit, dev is back to Synced and Healthy. The **prediction held**: the workload chart cannot loosen its own limits.*

---

# Task 9: Rebuild from Git

I did Task 9 before Task 7 because the `1.1` images were not available. Everything Task 7 needs is in Git, so the order does not matter for the rebuild.

![Before](docs/screenshots/37.png)

*Figure 37: Before: a fresh key backup, the commit hash, and all six Applications Synced and Healthy.*

![Destroy and recreate](docs/screenshots/38.png)

*Figure 38: At **02:34:39** I deleted the cluster and created a new, empty one.*

![Key restored](docs/screenshots/39.png)

*Figure 39: I restored the sealing key **before** the controller existed (the server-set fields are stripped in the pipe).*

![Waves](docs/screenshots/40.png)

*Figure 40: After the same two bootstrap commands, the Applications came back in wave order. The platform apps became Healthy only because the restored key decrypted the SealedSecrets, and there was only **one** key, so the controller reused my backup.*

![All healthy](docs/screenshots/41.png)

*Figure 41: After signing in with the new admin password and syncing staging, all six Applications are Synced and Healthy. Staging is at the same tag `v1.0.0`, and both smoke tests passed.*

![Dev after rebuild](docs/screenshots/42.png)

*Figure 42: I created a task in dev after the rebuild.*

![Staging after rebuild](docs/screenshots/43.png)

*Figure 43: I created a task in staging after the rebuild.*

**Time:** from `kind create cluster` (02:34:39) to a working dev frontend was about **6 minutes**. The database contents were lost, as expected, because data is not in Git. After the rebuild I took a fresh key backup again.

---

# Task 10 (bonus): Chart and values from separate sources

I changed `tasktracker-dev` from `source` to `sources`. Source 1 is the chart; source 2 has no path and only `ref: values`. The values file is now `$values/Assignments/Assignment-4/environments/dev/values.yaml`, relative to the repository root.

![Two sources](docs/screenshots/36.png)

*Figure 36: `argocd app get tasktracker-dev` shows two sources and Synced/Healthy.*

**When it is useful:** a platform team can pin the chart to a reviewed tag while each app team keeps its values in its own config repo that follows `main`. Teams can then change replicas or image tags without touching templates, and a chart upgrade becomes one deliberate `targetRevision` change.

---

# Rebuild the whole environment (commands)

From `Assignments/Assignment-4/`, with the pinned CLIs installed:

```bash
# 1. Cluster
kind create cluster --name dso202-gitops --config cluster/kind-cluster.yaml

# 2. Restore the sealing key BEFORE the controller exists
kubectl create namespace sealed-secrets
grep -v -E '^\s+(resourceVersion|uid|creationTimestamp):' ~/dso202-keys/sealing-key.backup.yaml | kubectl apply -f -

# 3. Bootstrap Argo CD (server-side apply)
kubectl apply -k bootstrap/argocd --server-side --force-conflicts
kubectl wait --for=condition=Available deployment --all -n argocd --timeout=900s
kubectl rollout status statefulset/argocd-application-controller -n argocd --timeout=900s

# 4. Bootstrap the root (the only hand-made Argo CD objects)
kubectl apply -f bootstrap/root
kubectl get applications -n argocd -w

# 5. Sign in and open the staging gate
kubectl port-forward svc/argocd-server -n argocd 8080:443        # own terminal
argocd admin initial-password -n argocd
argocd login localhost:8080 --username admin --insecure
argocd app sync tasktracker-staging

# 6. Use it
#   dev:     http://localhost:30080  (+ kubectl port-forward -n dso202-dev svc/tasktracker-backend 8082:8080)
#   staging: kubectl port-forward -n dso202-staging svc/tasktracker-frontend 8081:8080
#            kubectl port-forward -n dso202-staging svc/tasktracker-backend 8083:8080   -> http://localhost:8081

# 7. Fresh key backup from the new cluster
kubectl get secret -n sealed-secrets -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ~/dso202-keys/sealing-key.backup.yaml
chmod 600 ~/dso202-keys/sealing-key.backup.yaml
```

## Cleanup

```bash
kind delete cluster --name dso202-gitops
```

Git and the key backup are all that is needed to build it again. I **never** delete the `root` Application casually: its finalizer deletes every child Application and all the workloads.

## How credentials are handled

1. I store each password **once** in `secrets-plain/<env>.pass` (ignored by Git, mode 600) and generate `DB_*` and `POSTGRES_*` from it, so they cannot differ.
2. `kubectl create secret ... --dry-run=client -o yaml | kubeseal --format yaml` encrypts it with the controller's **public** key; the plaintext Secret is never written to disk or sent to the cluster.
3. Only `platform/<env>/tasktracker-credentials.sealed.yaml` is committed. With *strict* scope, name and namespace are part of the ciphertext, so dev and staging are sealed separately.
4. The controller decrypts it into the Secret `tasktracker-credentials`, and the chart only references it (`existingSecret`).
5. The private key is backed up in `~/dso202-keys/` (mode 600), outside every repository.
6. The `git log -p --all -S` search for every value prints nothing, and the plaintext inputs are deleted after sealing.

---

# Written answers

### Q1: Why is `platform` applied by hand while `dso202` is created by the root, and what is the risk if `dso202` could deploy into `argocd`?

The root Application has to belong to a project, and that project must already exist when I create the root. So `platform` cannot be delivered by the root it governs; it is part of the bootstrap, like Argo CD itself. Keeping `platform` out of the Git path the root reconciles also means a commit under `argocd/` cannot widen the most powerful project. `dso202` is a normal, narrow object, so creating it from Git makes its limits versioned and reviewed like any other change.

If `dso202` could deploy into the `argocd` namespace, a commit to the Task Tracker chart could create an `Application` or `AppProject` there, for example an Application in the `platform` project. That would give it administrator power over the whole cluster. This is why only `platform` may target `argocd`.

### Q2: What does strict scope prevent, and what is lost and what must be done if the sealing key is lost?

Strict scope ties the ciphertext to the Secret's **name and namespace**. Nobody can copy my dev SealedSecret into another namespace, or rename it, to make the controller decrypt my password for them, and a dev secret cannot be reused in staging.

If the sealing key is lost, **every SealedSecret in Git becomes permanently undecryptable**: the platform Applications go Degraded with `no key could decrypt secret`, and nothing in Git can fix it. I would have to get the values again (or choose new passwords and reset the database users), re-seal every environment against the new controller's public key, commit them, and take a new key backup straight away. That is why I backed up the key before sealing and again after the rebuild.

### Q3: What is the difference between Synced and Healthy?

**Synced** compares Git with the cluster: every rendered object exists with the same spec. **Healthy** says whether those objects actually **work**: Pods Ready, Deployments available, Jobs succeeded. They are independent.

Example from this assignment: after the first sync of dev, every manifest was applied, but the backend stayed `0/1` because its `DB_PASSWORD` did not match the database (`28P01`, `password authentication failed for user "tt_dev_owner"`). Its spec matched Git, but the readiness probe failed, so the backend was Progressing and then Degraded, not Healthy, and the frontend wave never started. It can also be provoked on purpose by committing an image tag that starts but never becomes Ready; it then becomes `Degraded` after `progressDeadlineSeconds: 120`.

### Q4: What does Argo CD RBAC control, and what does Kubernetes RBAC control?

| | Argo CD RBAC | Kubernetes RBAC (Assignment 2) |
|---|---|---|
| Controls | What a user can do **through Argo CD** (UI, CLI, API): view, sync, delete apps and projects, read logs | What an identity can do **against the Kubernetes API**: verbs on resources |
| Users | Argo CD accounts (`admin`, `reviewer`) or SSO users/groups | Users, Groups, ServiceAccounts |
| Configured in | `argocd-cm` (accounts) and `argocd-rbac-cm` (`policy.csv`) | `Role`/`RoleBinding`, `ClusterRole`/`ClusterRoleBinding` (`platform/<env>/rbac.yaml`) |

They are separate. My reviewer can read Pod logs in Argo CD without any Kubernetes credentials, because the Argo CD server reads them with its own ServiceAccount.

With **SSO**, the local `accounts.reviewer` would be removed, and `policy.csv` would give roles to the **identity provider's groups** instead of named accounts. For example: `p, role:dso202-viewer, applications, get, dso202/*, allow`, `p, role:dso202-viewer, logs, get, dso202/*, allow` and `g, dso202-reviewers, role:dso202-viewer`. Who is a reviewer would then be managed in the identity provider.

### Q5: Why is `argocd app rollback` refused, what is the GitOps equivalent, and why `git revert`?

`tasktracker-dev` has automated sync. A rollback would put the cluster on an older revision while Git still says the newer one, and the next reconciliation would undo the rollback. That is why Argo CD refuses rollback when automated sync is on.

The GitOps equivalent is to **change Git**: `git revert <bad-commit>` in a pull request. Argo CD then deploys the reverted state because it **is** the desired state. `git revert` is better than deleting the commit because:
- the history stays complete (principle 2), showing what was released and how it was undone;
- it needs no force-push that would break other clones, tags and `argocd app history`;
- the revert itself can be reviewed.

I used exactly this in Task 8, Drill 4 (`511e306` reverts `a25c971`).

### Q6 (a): One repository: two advantages and two disadvantages

**Advantages**
1. One history: a chart change and the values change that needs it are in the same commit and the same tag (`v1.0.0` pins both for staging), so a promotion is one `targetRevision` change.
2. Simple to use and review: one URL in every project, one clone, one place for the assessor.

**Disadvantages**
1. Everything in the repo (screenshots, docs) is cloned by Argo CD. My module repository is about 35 MB, and its first clone failed many times on my slow connection.
2. No separation of duties: whoever can change the chart can also change environment config and the Argo CD objects in `argocd/`. Argo CD's best practice of separating config from source exists for this reason.

### Q6 (b): What is not under GitOps control, and how production handles it

| Item | How a production team usually handles it |
|---|---|
| Bootstrap layer (Argo CD install and its ConfigMaps, e.g. the Task 6 RBAC rule) | Argo CD manages itself with an Application, or IaC (Terraform, Cluster API) installs it |
| The root Application and `platform` project | Created by the cluster-provisioning pipeline, or an ApplicationSet in a management cluster |
| The sealing key | Kept in a secret manager or KMS (e.g. Vault) with automatic backup and rotation, or replaced by External Secrets |
| Database contents | Regular backups (pg_dump, volume snapshots, Velero) with tested restores, or a managed database |
| The cluster itself | Infrastructure as code with its own pipeline |

---

# Problems faced

**1. Argo CD could not clone my repository (Task 3).** The root stayed `Unknown` with `context deadline exceeded`. The repo-server log showed `git fetch ... failed timeout after 1m30s`. My module repo is about 35 MB (screenshots from earlier work) and my connection measured 17–40 KB/s, so the first clone could not finish in time. I added two bootstrap patches with longer timeouts (`ARGOCD_EXEC_TIMEOUT=60m`, repo-server timeouts 3600 s), committed and re-applied them, and restarted the controller and API server. The connection still dropped mid-download (`early EOF`), so in the end I moved to a better network, and the clone finished in about a minute. Later fetches are small.

**2. Plaintext saved in the wrong place (Task 4).** My first `dev.env` was saved in the `Assignment-4` folder instead of `secrets-plain/`, where `.gitignore` does not cover it, and the sealed files came out empty. I moved it into `secrets-plain/` before any `git add` and sealed again. Nothing was committed.

**3. Username already in history (Task 4).** The history search found `taskuser` in my Assignment 1–3 commits. I changed to new users `tt_dev_owner` and `tt_stg_owner` before any database existed, then re-sealed.

**4. Backend could not log in to the database (Task 5).** The backend stayed `0/1` with `28P01 password authentication failed`. By comparing fingerprints of the Secret keys (never the values) I found that `DB_PASSWORD` and `POSTGRES_PASSWORD` were different in both environments: I had typed the two lines differently. I now store each password **once** and generate both lines from it. I re-sealed, updated the existing dev database user with `ALTER USER`, and restarted the backend Pod. The wave gate helped here: the frontend and smoke test never started against the broken backend.

**5. Smoke test resources (Task 5).** The brief's listing uses 10m CPU and 16Mi memory, but my Assignment 2 LimitRange has a minimum of 50m and 64Mi. I used 50m and 64Mi so the Job would be admitted.

**6. No LOGS tab for the reviewer (Task 6).** Even after the logs rule, the UI showed no LOGS tab. Through the API I found that Argo CD hides child objects whose kind the project does not allow. My `dso202` whitelist only listed the chart's kinds, so the Pods and ReplicaSets were hidden. I added `ReplicaSet` and `Pod` to the whitelist with a comment.

**7. Login after the rebuild (Task 9).** `argocd login` failed because I pasted all the commands at once and the password prompt read the next line. Logging in on its own worked.

**8. Missing release images (Task 7).** The tutor's `1.1` images were not on Docker Hub, so Task 7 is still pending.

# Conclusion

Before this assignment I deployed things by typing commands myself. Now I understand a different way of working: I describe what I want in Git, and Argo CD makes the cluster match it. After the first setup I didn't need to `kubectl apply` my app anymore. I just committed and pushed, and the change showed up in the cluster about a minute later. That felt strange at first, but it also felt much safer, because every change now has a history.

The drills made the GitOps ideas real for me. When I scaled the dev backend by hand, it went back to 1 in a few seconds, so I saw that Git is the boss, not me. In staging the same change was only reported, which showed me how a manual sync works as a gate before something goes live. Deleting a file and watching the object disappear, and seeing Argo CD refuse a ResourceQuota my project didn't allow, taught me that the rules are enforced no matter who makes the commit.

I also learned how to keep passwords in Git without exposing them. With Sealed Secrets I can commit an encrypted file safely, but I now understand that the sealing key is the one thing I must never lose, and that one wrong line in a secret file can stop the whole app.

Honestly, most of my learning came from things going wrong: my slow internet stopping Argo CD from downloading the repo, two password lines that didn't match, and a logs tab that was hidden by my own security settings. Each time, reading the logs told me what was wrong, and I fixed it through Git instead of patching the cluster by hand. The best moment was deleting the whole cluster and getting everything back in about six minutes from just my repository and one key. That is when GitOps really made sense to me.
