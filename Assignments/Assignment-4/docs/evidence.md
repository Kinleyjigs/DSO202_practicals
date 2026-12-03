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

## Task 2

## Task 3

## Task 4

## Task 5

## Task 6

## Task 7

## Task 8

## Task 9
