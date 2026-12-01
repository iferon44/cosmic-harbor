# cosmic-harbor: официальная Fedora COSMIC Atomic + Steam и кодеки из RPM Fusion.
# Версию Fedora меняйте здесь (или передайте --build-arg FEDORA_VERSION=46).
ARG FEDORA_VERSION=45

FROM quay.io/fedora-ostree-desktops/cosmic-atomic:${FEDORA_VERSION}

COPY build_files/build.sh /tmp/build.sh

RUN bash /tmp/build.sh && \
    rm -rf /tmp/* /var/cache/* /var/log/* /var/tmp/* && \
    bootc container lint
