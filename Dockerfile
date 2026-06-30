# AgentSec Platform - monorepo dockerfile
#
# Builds any service in the monorepo via a single ARG.
# Usage:
#   docker build --build-arg service_name=gateway -t agentsec-gateway .
#
# The build context MUST be the repository root so that shared packages
# (internal/, proto/) are available to every service module.
#
# Docker compose  / local dev:
#   docker-compose build --build-arg service_name=gateway gateway
# 
# Passed by CI (build-ecs-action) as --build-arg SERVICE_NAME=<service>

ARG GO_IMAGE=1.24-alpine
ARG ECR_BASE_URL=<TODO: set this>

# --- Stage 1: Build ---
FROM golang:${GO_IMAGE} AS build

ARG service_name
ARG BUILD_STAMP
ARG GIT_COMMIT_ID
ARG GIT_PRIMARY_BRANCH
ARG GIT_REPO_URL
ARG HOST_NAME
ARG GIT_COMMIT_AUTHOR

# Alpine build tools required for CGO-enables packages (e.g. rego evaluation)
RUN apk add --no-cache build-base tzdata

WORKDIR /workspace

# --- Dependency layer (cache-friendly) ---
COPY go.work* ./

# Copy shared internal packages (used by all services)
COPY internal/... ./internal/

# Copy generated proto stubs (if directory exists at build time)
COPY proto/... ./proto/

# Copy the specific service being built
COPY services/${service_name}/ ./services/${service_name}/

# Copy SDK if it exists (optional - only needed for services that import it)
# Using a conditional trick: copy to a temp path that we ignore if missing
COPY sdk/ ./sdk/

# --- Compile ---
RUN cd services${service_name} && \
    CGO_ENABLED=0 \
    GOOS=linux \
    GOARCH=amd64 \
    go build \
        -a \
        -ldflags="-w -s \
        -X main.buildStamp=${BUILD_STAMP} \
        -X main.GitCommitId=${GIT_COMMIT_ID} \
        -X main.GutBranch=${GIT_PRIMARY_BRANCH}" \
        -o /app/main \
        ./...

# --- Stage 2: Runtime Image ---
# Use hardened Go base image (non-root user, minimal OS surface).
# TODO: change this to the correct image
FROM ${ECR_BASE}/golang-base:3 AS artifact

ARG service_name
ARG SERVICE_PORT=8443

ENV ENV=dev
ENV AWS_REGION=ap-south-1
# AppConfig integration - override at runtime via K8s env
ENV CONFIG_APP_TYPE=appconfig
ENV CONFIG_APP_NAME=agentsec-${service_name}

WORKDIR /app

# Timezone data (required for CSCRF audit timestamps in IST)
COPY --from=build /usr/share/zoneinfo/ /usr/share/zoneinfo
ENV TZ=Asia/Kolkata

# Binary only - no source code in the runtime image
COPY --from=build /app/main /app/main

HEALTHCHECK NONE
EXPOSE ${SERVICE_PORT}

RUN printf '#!/bin/sh\nexec /app/main\n' > /app/entrypoint.sh && \
    chmod +x /app/entrypoint.sh

ENTRYPOINT ["/app/entrypoint.sh"]
