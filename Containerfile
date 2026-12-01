# cosmic-harbor: Fedora COSMIC Atomic + ядро CachyOS, Steam, Faugus, Claude, Antigravity, кодеки.
# Версию Fedora меняйте здесь (или передайте --build-arg FEDORA_VERSION=46).
ARG FEDORA_VERSION=45

FROM quay.io/fedora-ostree-desktops/cosmic-atomic:${FEDORA_VERSION}

# Ядро: cachyos (BORE, NTSync, HDR для AMD) или fedora (штатное)
ARG KERNEL=cachyos

COPY build_files /tmp/build_files

RUN bash /tmp/build_files/build.sh && \
    rm -rf /tmp/* /var/cache/* /var/log/* /var/tmp/* && \
    bootc container lint
