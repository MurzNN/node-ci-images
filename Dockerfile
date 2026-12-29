# syntax=docker/dockerfile:1

ARG NODE_MAJOR=24
ARG DEBIAN_RELEASE=trixie
# "base" or "browsers".
ARG IMAGE_STAGE=base
ARG KANIKO_TAG=v1.28.5-slim

FROM ghcr.io/osscontainertools/kaniko:${KANIKO_TAG} AS kaniko

FROM node:${NODE_MAJOR}-${DEBIAN_RELEASE}-slim AS base

ARG PNPM_VERSION=12
ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

RUN --mount=type=bind,source=scripts/install-tools.sh,target=/tmp/install-tools.sh \
    bash /tmp/install-tools.sh

# Kaniko leaves /kaniko untouched while it unpacks a base image, so kubectl
# lives there too and survives a build in the same container.
COPY --from=kaniko /kaniko /kaniko
ARG KUBECTL_VERSION=v1.37.0
RUN --mount=type=bind,source=scripts/install-kubectl.sh,target=/tmp/install-kubectl.sh \
    bash /tmp/install-kubectl.sh

FROM base AS browsers

ENV PLAYWRIGHT_BROWSERS_PATH=/ms-playwright

ARG PLAYWRIGHT_VERSION
# Browser families whose OS libraries are needed, e.g. "chromium firefox".
# Declared before BROWSERS so chromium and chromium-headless share this layer.
ARG BROWSER_DEPS
RUN --mount=type=bind,source=scripts/install-browsers.sh,target=/tmp/install-browsers.sh \
    bash /tmp/install-browsers.sh deps

ARG BROWSERS
ENV PLAYWRIGHT_VERSION=${PLAYWRIGHT_VERSION}
RUN --mount=type=bind,source=scripts/install-browsers.sh,target=/tmp/install-browsers.sh \
    bash /tmp/install-browsers.sh install

FROM ${IMAGE_STAGE}
