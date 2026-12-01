# cosmic-harbor: Fedora Kinoite (KDE Plasma) + ядро CachyOS, Steam, Faugus, Claude, Antigravity, кодеки.
# Раньше база была COSMIC Atomic; имя образа осталось прежним, чтобы не сломать обновления.
# Версию Fedora меняйте здесь (или передайте --build-arg FEDORA_VERSION=46).
ARG FEDORA_VERSION=45

FROM quay.io/fedora-ostree-desktops/kinoite:${FEDORA_VERSION}

# Ядро: cachyos (BORE, NTSync, HDR для AMD) или fedora (штатное)
ARG KERNEL=cachyos

COPY build_files /tmp/build_files

# Ключ подписи ядра для Secure Boot передаётся как секрет и в образ не попадает
RUN --mount=type=secret,id=sbkey \
    bash /tmp/build_files/build.sh && \
    rm -rf /tmp/* /var/cache/* /var/log/* /var/tmp/* && \
    bootc container lint
