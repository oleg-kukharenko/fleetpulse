# Toolchain for proto/: buf (lint, generate) and the code generators for Go,
# TypeScript and C (nanopb). Every version is a build argument from
# ci/ci.yaml (containers.images.proto.build.args); the image tag is a hash of
# this file and the arguments, so a change rebuilds it.
ARG GO_IMAGE
ARG NODE_IMAGE

FROM ${GO_IMAGE} AS go
ARG BUF_VERSION
ARG PROTOC_GEN_GO_VERSION
RUN GOBIN=/out CGO_ENABLED=0 go install github.com/bufbuild/buf/cmd/buf@${BUF_VERSION} \
 && GOBIN=/out CGO_ENABLED=0 go install google.golang.org/protobuf/cmd/protoc-gen-go@${PROTOC_GEN_GO_VERSION}

FROM ${NODE_IMAGE}
ARG PROTOC_GEN_ES_VERSION
ARG NANOPB_VERSION
ARG NANOPB_SHA256
ARG GRPCIO_TOOLS_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 python3-venv ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
RUN python3 -m venv /opt/venv \
 && /opt/venv/bin/pip install --no-cache-dir grpcio-tools==${GRPCIO_TOOLS_VERSION}
# nanopb: generator and C runtime from one release archive, checksum-verified
RUN curl -fsSL -o /tmp/nanopb.tgz https://github.com/nanopb/nanopb/archive/refs/tags/nanopb-${NANOPB_VERSION}.tar.gz \
 && echo "${NANOPB_SHA256}  /tmp/nanopb.tgz" | sha256sum -c - \
 && mkdir /opt/nanopb && tar -xzf /tmp/nanopb.tgz -C /opt/nanopb --strip-components=1 \
 && rm /tmp/nanopb.tgz
ENV PATH=/opt/venv/bin:/opt/nanopb/generator:$PATH
# the generator compiles nanopb.proto on first use; do it now, as the image
# is later run by an unprivileged user
RUN cd /opt/nanopb/generator/proto && python3 -m grpc_tools.protoc -I. --python_out=. nanopb.proto
RUN npm install -g @bufbuild/protoc-gen-es@${PROTOC_GEN_ES_VERSION}
COPY --from=go /out/ /usr/local/bin/
