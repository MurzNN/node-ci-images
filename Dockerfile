# syntax=docker/dockerfile:1

ARG NODE_MAJOR=24
ARG DEBIAN_RELEASE=trixie
# "base" or "browsers".
ARG IMAGE_STAGE=base

FROM node:${NODE_MAJOR}-${DEBIAN_RELEASE}-slim AS base

ARG PNPM_VERSION=12
ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

RUN --mount=type=bind,source=scripts/install-tools.sh,target=/tmp/install-tools.sh \
    bash /tmp/install-tools.sh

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
