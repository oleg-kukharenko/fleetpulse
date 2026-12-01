# Build environment of the Flutter app: a pinned JDK plus the tools Flutter
# expects. Flutter, the Android SDK and the Gradle cache are mounted from the
# host (ci/ci.yaml: containers.images.app.host_mounts, ADR 0002).
ARG JDK_IMAGE
FROM ${JDK_IMAGE}
ARG BUF_VERSION
ARG BUF_SHA256
RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl unzip xz-utils ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && git config --system --add safe.directory '*'
# buf for the Dart protobuf code (protoc-gen-dart runs from the pub cache)
RUN curl -fsSL -o /usr/local/bin/buf https://github.com/bufbuild/buf/releases/download/${BUF_VERSION}/buf-Linux-x86_64 \
 && echo "${BUF_SHA256}  /usr/local/bin/buf" | sha256sum -c - \
 && chmod +x /usr/local/bin/buf
ENV ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    PATH=/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:/cache/home/.pub-cache/bin:$PATH \
    FLUTTER_SUPPRESS_ANALYTICS=true \
    PUB_CACHE=/cache/home/.pub-cache
