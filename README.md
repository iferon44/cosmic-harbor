# cosmic-harbor

Свой образ Fedora COSMIC Atomic: официальный `quay.io/fedora-ostree-desktops/cosmic-atomic:45`
плюс то, что нужно сверху:

- **RPM Fusion** (free + nonfree)
- **Steam** — прямо в образе, без Flatpak, плюс `steam-devices` (udev-правила для геймпадов)
- **Faugus Launcher** — игры не из Steam через UMU/Proton (из Copr `faugus/faugus-launcher`,
  репозиторий подключается только на время сборки)
- **Игровые инструменты**: `gamescope`, `gamemode`, `mangohud`, `vkBasalt` (+ 32-битные версии)
- **Кодеки**: полный `ffmpeg`, аппаратное декодирование H.264/HEVC на AMD (`mesa-va-drivers-freeworld`)

### Claude и Antigravity

Ставятся скриптом [build_files/apps.sh](build_files/apps.sh), всегда последняя версия на момент сборки:

| Что | Команда | Откуда | Проверка |
|---|---|---|---|
| Claude Code (CLI) | `claude` | официальный dnf-репозиторий Anthropic, канал `stable` | подпись RPM, отпечаток ключа `31DD DE24 … 1A7E CACE` |
| Claude Desktop | `claude-desktop` | официальный apt-репозиторий Anthropic (`.deb` распаковывается в `/usr/lib/claude-desktop`) | подпись `InRelease` → SHA256 списка пакетов → SHA256 `.deb` |
| Antigravity 2.x | `antigravity` | официальная лента релизов Google, архив в `/usr/lib/antigravity` | только HTTPS — Google не публикует контрольных сумм |
| Antigravity CLI | `agy` | официальный манифест Google | SHA-512 из манифеста |

Сами приложения внутри образа не обновляются (`/usr` только для чтения) — свежие версии
приходят со следующей ежедневной сборкой. Самообновление `agy` выключено
(`AGY_CLI_DISABLE_AUTO_UPDATE=true`). Для режима Cowork в Claude Desktop добавлены `qemu` и `OVMF`.

### Ядро CachyOS

Основной образ (`latest`) собирается с ядром **kernel-cachyos** из официального порта CachyOS для
Fedora (Copr `bieszczaders/kernel-cachyos`): планировщик BORE, встроенный NTSync, HDR-патчи для AMD,
sched-ext, BBRv3. Скрипт — [build_files/kernel.sh](build_files/kernel.sh).

Условия: процессор с **x86-64-v3** (проверка: `/lib64/ld-linux-x86-64.so.2 --help | grep supported`)
и **выключенный Secure Boot** — ядро не подписано. SELinux-переключатель
`domain_kernel_load_modules`, который требует этот порт, включается сервисом
`harbor-cachyos-selinux.service` при первой загрузке.

Рядом собирается запасной образ с обычным ядром Fedora — всё остальное в нём то же самое:

| Тег | Ядро |
|---|---|
| `latest`, `45`, `45-ГГГГММДД` | CachyOS |
| `fedora-kernel`, `45-fedora-kernel`, `45-fedora-kernel-ГГГГММДД` | Fedora |

Переключиться на ядро Fedora и обратно:

```bash
sudo bootc switch ghcr.io/<логин>/cosmic-harbor:fedora-kernel
sudo bootc switch ghcr.io/<логин>/cosmic-harbor:latest
```

### Твики из Bazzite

Лежат в [build_files/system/](build_files/system/) и копируются в образ как есть:

| Файл | Что делает |
|---|---|
| `usr/lib/sysctl.d/60-harbor-gaming.conf` | `vm.max_map_count` для тяжёлых игр, `kernel.split_lock_mitigate=0` против фризов |
| `usr/lib/modules-load.d/ntsync.conf` | загружает `ntsync` — быстрая синхронизация потоков для Wine/Proton |

Что из Bazzite **специально не взято**, чтобы система оставалась «тихой гаванью»: своё ядро и
свой mesa, драйверы xone/xpadneo (akmods), режим Steam Gaming Mode, утилиты для портативных консолей.

Образ собирается GitHub Actions каждый день после ночной сборки Fedora и публикуется в
`ghcr.io/<логин>/cosmic-harbor`. Если сборка сломалась, обновление просто не придёт —
система останется на последнем рабочем образе.

## Первая настройка

1. Создайте на GitHub **публичный** репозиторий `cosmic-harbor` и запушьте в него эти файлы.
2. Вкладка **Actions** → workflow **build** → *Run workflow* (или просто дождитесь пуша).
3. После первой успешной сборки: ваш профиль → **Packages** → `cosmic-harbor` →
   *Package settings* → проверьте, что **Visibility: Public**. Иначе компьютер не сможет скачать образ.

## Переход на свой образ

Поставьте обычную Fedora COSMIC Atomic с флешки, затем:

```bash
sudo bootc switch ghcr.io/<логин>/cosmic-harbor:latest
systemctl reboot
```

Проверить, на каком образе система:

```bash
bootc status
```

## Обновления и откат

- Обновления приходят сами (или вручную: `sudo bootc upgrade`), применяются после перезагрузки.
- Откат на предыдущий образ: выбрать его в меню загрузки или `sudo bootc rollback`.
- Вернуться на официальный образ: `sudo bootc switch quay.io/fedora-ostree-desktops/cosmic-atomic:45`.

## Добавить пакет

Допишите его в `PACKAGES` в [build_files/build.sh](build_files/build.sh), сделайте `git push` —
через ~15 минут образ пересоберётся, а система получит его при следующем обновлении.

## Новая версия Fedora

Поменяйте `FEDORA_VERSION` в [.github/workflows/build.yml](.github/workflows/build.yml) и в
[Containerfile](Containerfile). Если RPM Fusion ещё не успел за новой версией, сборка упадёт —
это безопасно, просто подождите и запустите снова.

## Проверить сборку локально

```bash
podman build -t cosmic-harbor .
```
