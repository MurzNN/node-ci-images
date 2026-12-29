#!/usr/bin/env bash
# Install a checksum-verified kubectl into /kaniko and link it onto PATH.
set -euo pipefail

: "${KUBECTL_VERSION:?KUBECTL_VERSION must be set}"

arch="$(dpkg --print-architecture)"
url="https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${arch}/kubectl"

curl -fsSL --retry 3 -o /kaniko/kubectl "$url"
checksum="$(curl -fsSL --retry 3 "${url}.sha256")"
echo "${checksum}  /kaniko/kubectl" | sha256sum -c -
chmod 0755 /kaniko/kubectl
ln -sf /kaniko/kubectl /usr/local/bin/kubectl
