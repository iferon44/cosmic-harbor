# cosmic-harbor

Свой образ Fedora Kinoite (KDE Plasma): официальный `quay.io/fedora-ostree-desktops/kinoite:45`
плюс то, что нужно сверху. Раньше базой была COSMIC Atomic; имя образа `cosmic-harbor` осталось
прежним, чтобы не сломать обновления и ссылки.

- **RPM Fusion** (free + nonfree)
- **Steam** — прямо в образе, без Flatpak, плюс `steam-devices` (udev-правила для геймпадов)
- **Faugus Launcher** — игры не из Steam через UMU/Proton (из Copr `faugus/faugus-launcher`,
  репозиторий подключается только на время сборки)
- **Игровые инструменты**: `gamescope`, `gamemode`, `mangohud`, `vkBasalt` (+ 32-битные версии)
- **Кодеки**: полный `ffmpeg`, аппаратное декодирование H.264/HEVC на AMD (`mesa-va-drivers-freeworld`)
- **Kitty** — терминал по умолчанию в KDE («Открыть в терминале» и т. п.; Konsole остаётся, Ctrl+Alt+T по-прежнему открывает его), **unrar**, **glances**
- **Flathub** — подключается целиком при первой загрузке; репозиторий Flatpak от Fedora убирается,
  если из него ничего не установлено (чтобы в магазине не было дублей)
- **Автообновления** — система и Flatpak-приложения обновляются сами (подробнее ниже)

### Claude, Antigravity и Chrome

Ставятся скриптом [build_files/apps.sh](build_files/apps.sh), всегда последняя версия на момент сборки:

| Что | Команда | Откуда | Проверка |
|---|---|---|---|
| Claude Code (CLI) | `claude` | официальный dnf-репозиторий Anthropic, канал `stable` | подпись RPM, отпечаток ключа `31DD DE24 … 1A7E CACE` |
| Claude Desktop | `claude-desktop` | официальный apt-репозиторий Anthropic (`.deb` распаковывается в `/usr/lib/claude-desktop`) | подпись `InRelease` → SHA256 списка пакетов → SHA256 `.deb` |
| Antigravity 2.x | `antigravity` | официальная лента релизов Google, архив в `/usr/lib/antigravity` | только HTTPS — Google не публикует контрольных сумм |
| Antigravity CLI | `agy` | официальный манифест Google | SHA-512 из манифеста |
| Google Chrome — **браузер по умолчанию** | `google-chrome` | официальный RPM-репозиторий Google | подпись RPM, отпечаток ключа `EB4C 1BFD … D38B 4796` |

Сами приложения внутри образа не обновляются (`/usr` только для чтения) — свежие версии
приходят со следующей ежедневной сборкой. Самообновление `agy` выключено
(`AGY_CLI_DISABLE_AUTO_UPDATE=true`). Chrome перенесён из `/opt` в `/usr/lib/google`
(на Atomic `/opt` не обновляется с образом), назначен браузером по умолчанию и заменяет
Firefox на панели задач Plasma. Firefox остаётся установленным.

Claude Desktop на Fedora Anthropic официально не поддерживает (только Debian и Ubuntu), здесь он
распаковывается из их `.deb` как есть. Для режима Cowork в образе есть `qemu`, `OVMF`, `virtiofsd`
и модуль `vhost_vsock`. Один раз выполните `ujust cowork-setup` (добавит вас в группу `kvm`),
перелогиньтесь и включите виртуализацию в прошивке.

### Ядро CachyOS

Основной образ (`latest`) собирается с ядром **kernel-cachyos** из официального порта CachyOS для
Fedora (Copr `bieszczaders/kernel-cachyos`): планировщик BORE, встроенный NTSync, HDR-патчи для AMD,
sched-ext, BBRv3. Скрипт — [build_files/kernel.sh](build_files/kernel.sh).

Условие: процессор с **x86-64-v3** (проверка: `/lib64/ld-linux-x86-64.so.2 --help | grep supported`).
SELinux-переключатель `domain_kernel_load_modules`, который требует этот порт, включается сервисом
`harbor-cachyos-selinux.service` при первой загрузке.

### Secure Boot

Ядро CachyOS при каждой сборке подписывается собственным ключом cosmic-harbor (как ключ
akmods в Bazzite). Модули ядра уже подписаны ключом сборки CachyOS. Чтобы прошивка доверяла
ключу, его один раз записывают в MOK — так же, как в Bazzite:

```bash
ujust enroll-secure-boot-key
```

После перезагрузки появится синий экран **MOK Manager**:
*Enroll MOK → Continue → Yes →* пароль **`cosmicharbor`** *→ Reboot*.

- Публичный сертификат: [build_files/system/usr/share/cosmic-harbor/secure-boot.der](build_files/system/usr/share/cosmic-harbor/secure-boot.der)
  (в системе — `/usr/share/cosmic-harbor/secure-boot.der`).
- Приватный ключ хранится **только** в секрете репозитория `SB_PRIVATE_KEY`
  (Settings → Secrets and variables → Actions). Без него сборка с ядром CachyOS
  останавливается, чтобы не выпустить неподписанное ядро.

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

## Установочный ISO

ISO собирается из готового образа: **Actions → build-iso → Run workflow** (тег `latest` — ядро
CachyOS, `fedora-kernel` — ядро Fedora). Через ~30 минут файл появится на странице запуска
в разделе **Artifacts** (скачать может только вошедший в GitHub). Настройки —
[disk_config/iso.toml](disk_config/iso.toml).

- Образ уже внутри ISO, интернет при установке не нужен. После установки система
  сама переключается на `ghcr.io/iferon44/cosmic-harbor`, обновления приходят оттуда.
- Установщик как обычно спрашивает диск, пользователя, язык и часовой пояс.
  Автоматическая разметка в Fedora — **Btrfs** со сжатием zstd.
- Если Secure Boot включён, установщик сам ставит ключ cosmic-harbor в очередь (как Bazzite):
  при первой перезагрузке — синий экран MOK Manager, *Enroll MOK → Continue → Yes →*
  пароль **`cosmicharbor`** *→ Reboot*.
- Ядру CachyOS нужен процессор с x86-64-v3. Для старого процессора соберите ISO с `fedora-kernel`.

**Запись на флешку.** Подойдёт Fedora Media Writer, Rufus (режим DD), balenaEtcher или `dd`.
С **Ventoy** — только версии **1.1.18 и новее**: в Fedora 45 dracut хранит хуки в
`/var/lib/dracut/hooks`, и Ventoy 1.1.17 и старше зависает на `dracut-initqueue`
(это касается любых ISO Fedora 45, не только этого). Обновить Ventoy без потери файлов:
`sudo ventoy -u /dev/sdX` (или `Ventoy2Disk.sh -u /dev/sdX`).

## Установка с официального ISO Fedora

Secure Boot можно не выключать.

1. Поставьте обычную **Fedora Kinoite** (KDE Plasma) с флешки.
2. Перейдите на образ со штатным ядром — он загрузится с Secure Boot сразу:
   ```bash
   sudo bootc switch ghcr.io/iferon44/cosmic-harbor:fedora-kernel
   systemctl reboot
   ```
3. Включите ядро CachyOS — команда сама запишет ключ Secure Boot, если он включён:
   ```bash
   ujust kernel-cachyos
   systemctl reboot
   ```
4. На синем экране MOK Manager: *Enroll MOK → Continue → Yes →* пароль **`cosmicharbor`** *→ Reboot*.

Если Secure Boot выключен, шаги 2–4 можно заменить одной командой
`sudo bootc switch ghcr.io/iferon44/cosmic-harbor:latest`.

### Переход с COSMIC Atomic (или другого рабочего стола)

Те же команды `bootc switch` работают и с уже установленной Fedora Atomic. Домашняя папка сохранится,
но на всякий случай скопируйте важное. Экран входа в Kinoite 45 — Plasma Login Manager
(`plasmalogin.service`). Прежний рабочий стол мог оставить в `/etc` ссылку на свой экран входа;
образ при каждой загрузке проверяет её и при необходимости сам переключает на `plasmalogin`
(юнит `harbor-fix-display-manager`). Если образ у вас ещё старой сборки и загрузка остановилась
в текстовой консоли, выполните в ней `sudo systemctl enable --force plasmalogin.service`
и перезагрузитесь.

### Команды ujust

| Команда | Что делает |
|---|---|
| `ujust` | список команд |
| `ujust status` | текущий образ, ядро, Secure Boot и ключ |
| `ujust update` | обновить систему и Flatpak-приложения |
| `ujust auto-updates on` / `off` | включить / выключить автообновления |
| `ujust rollback` | вернуться к предыдущей версии |
| `ujust kernel-cachyos` / `ujust kernel-fedora` | переключить ядро |
| `ujust enroll-secure-boot-key` / `ujust remove-secure-boot-key` | записать / убрать ключ Secure Boot |
| `ujust cowork-setup` | подготовить режим Cowork в Claude Desktop (группа `kvm`) |

Проверить, на каком образе система:

```bash
bootc status
```

## Обновления и откат

- **Система** обновляется сама: раз в день `rpm-ostreed-automatic.timer` скачивает свежий образ
  и готовит его к следующей перезагрузке. Сам компьютер не перезагружается — новая версия
  включится, когда вы перезагрузитесь сами.
- **Flatpak-приложения** (общие и пользовательские) обновляются раз в день таймерами
  `harbor-flatpak-update.timer` и `harbor-flatpak-user-update.timer`.
- Вручную: `ujust update`. Выключить автообновления: `ujust auto-updates off`.
- Откат на предыдущий образ: выбрать его в меню загрузки или `sudo bootc rollback`.
- Вернуться на официальный образ: `sudo bootc switch quay.io/fedora-ostree-desktops/kinoite:45`.

## Добавить пакет

Допишите его в `PACKAGES` в [build_files/build.sh](build_files/build.sh), сделайте `git push` —
через ~15 минут образ пересоберётся, а система получит его при следующем обновлении.

## Новая версия Fedora

Поменяйте `FEDORA_VERSION` в [.github/workflows/build.yml](.github/workflows/build.yml) и в
[Containerfile](Containerfile). Если RPM Fusion ещё не успел за новой версией, сборка упадёт —
это безопасно, просто подождите и запустите снова.

## Проверить сборку локально

```bash
touch /tmp/empty-key
podman build --secret id=sbkey,src=/tmp/empty-key -t cosmic-harbor .
```

С пустым ключом ядро получится неподписанным — для проверки этого достаточно.
