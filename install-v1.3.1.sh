#!/bin/sh
set -eu
umask 077
fail() { printf 'Luch VPN: %s\n' "$1" >&2; if [ -n "${log:-}" ]; then printf 'Ошибка: %s\n' "$1" >> "$log"; fi; exit 1; }
[ "$(id -u)" = 0 ] || fail 'установку нужно запускать от имени root'
[ -r /etc/openwrt_release ] || fail 'не удалось определить OpenWrt'
log=$(mktemp /tmp/luch-install.XXXXXX) || fail 'не удалось создать журнал установки'
tmp=''
cleanup() { [ -z "$tmp" ] || rm -f "$tmp"; }
trap 'status=$?; cleanup; if [ -n "$log" ]; then if [ "$status" -ne 0 ]; then printf "Luch VPN: подробности ошибки: %s\n" "$log" >&2; else rm -f "$log"; fi; fi; exit "$status"' 0
release=''
arch=''
while IFS='=' read -r field value; do
    case "$field" in DISTRIB_RELEASE) release=$value ;; DISTRIB_ARCH) arch=$value ;; esac
done < /etc/openwrt_release
release=${release#\'}; release=${release%\'}; release=${release#\"}; release=${release%\"}
arch=${arch#\'}; arch=${arch%\'}; arch=${arch#\"}; arch=${arch%\"}
[ -n "$release" ] || fail 'не удалось определить версию OpenWrt'
# Read the package ABI when old OpenWrt images omit DISTRIB_ARCH. Never
# derive package names from uname alone: endian and ARM ABI must agree.
if [ -z "$arch" ]; then
    if command -v apk >/dev/null 2>&1; then
        arch=$(apk --print-arch 2>> "${log:-/dev/null}") || fail 'не удалось узнать архитектуру пакетов через apk'
    elif command -v opkg >/dev/null 2>&1; then
        arch_output=$(opkg print-architecture 2>> "${log:-/dev/null}") || fail 'не удалось узнать архитектуру пакетов через opkg'
        arch=$(printf '%s\n' "$arch_output" | awk '
            BEGIN { priority=-2147483649 }
            NF == 0 { next }
            NF != 3 || $1 != "arch" || $3 !~ /^-?[0-9]+$/ || $3+0 < -2147483648 || $3+0 > 2147483647 { invalid=1; next }
            $2 == "all" || $2 == "noarch" { next }
            $2 !~ /^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || length($2) > 64 { invalid=1; next }
            $3+0 > priority { priority=$3+0; selected=$2; ambiguous=0; next }
            $3+0 == priority && selected != $2 { ambiguous=1 }
            END { if (invalid || ambiguous || selected == "") exit 1; print selected }
        ') || fail 'opkg сообщил неоднозначную или некорректную архитектуру пакетов'
    else
        fail 'не удалось определить архитектуру пакетов: нужны opkg или apk'
    fi
fi
[ "${#arch}" -le 64 ] || fail 'слишком длинная архитектура пакетов OpenWrt'
case "$arch" in
    ''|all|noarch|*[!A-Za-z0-9._+-]*) fail 'некорректная архитектура пакетов OpenWrt' ;;
esac
case "$(uname -m):$arch" in
    x86_64:x86_64|x86_64:amd64|i?86:i386*|i?86:386|i?86:x86|x86_64:i386*|x86_64:386|x86_64:x86) ;;
    aarch64:aarch64|aarch64:aarch64_*|aarch64:arm64) ;;
    armv[78]*:arm_cortex-a*|armv[78]*:armv7|armv[678]*:arm_arm1176*|armv[678]*:arm_mpcore*|armv[678]*:armv6|armv[5-8]*:arm_arm926*|armv[5-8]*:arm_xscale*|armv[5-8]*:arm_fa526*|armv[5-8]*:armv5) ;;
    mips*:mips_*|mips*:mipsel_*|mips*:mips|mips*:mipsle) ;;
    *) fail 'архитектура пакетов не соответствует процессору или для неё нет сборки Luch' ;;
esac

case "$release:$arch" in
    17.01.7:x86_64) digest='7655785390014fae93699ab80b346146464e6c38c7ada8e331530eb7ca62f5e3' ;;
    18.06.9:x86_64) digest='667a035397c90d1b30cc0250709613cdf2747896a4335a0902b8aeac1208675f' ;;
    19.07.10:x86_64) digest='805b943865dc7f18e9f2e061bc035e37fbe6d4c7540edfd26a149fc6858d1916' ;;
    21.02.7:x86_64) digest='6693289592945299cab4a892813f0ca4376aedbc25b385f62643e42115485522' ;;
    22.03.7:aarch64_cortex-a53) digest='5a4e2c50a8e9203abb934a51038a4182c6a5ee9017e5632b6f21db39185b6337' ;;
    22.03.7:x86_64) digest='d8686d39091833c746e34dd8a0e77170a5aa913e6c8028dd32826899ed6efb1b' ;;
    23.05.6:aarch64_generic) digest='e8670b26a1f06c9c5a9e6a63d1166ded5da4af3c33ac8dd9d5ceb2e85b411b33' ;;
    23.05.6:arm_cortex-a15_neon-vfpv4) digest='98cbd8f5edeec272786ff3245f70a39147f0dfe7e6993429a43cd7bd59c8a02e' ;;
    23.05.6:x86_64) digest='8341a1cc6fadc491bf82d63fec361709038f917cdd67c356d0ee5c94a2720f22' ;;
    24.10.8:aarch64_generic) digest='73b41ac9e31ae8ab64712077b273a767faeff6dae36ac144a4dcf3a9ca0c4685' ;;
    24.10.8:arm_cortex-a15_neon-vfpv4) digest='5a42adc3afda95d27820a16316af67946d57ea34aa67b6be87bb9a5598b5ddd9' ;;
    24.10.8:i386_pentium4) digest='cf7a57cf6cd4dd67a4fd7c3fa22d03f470efd855589e37ddf7b194ba6cbea1d8' ;;
    24.10.8:x86_64) digest='34a385694ffd4285605e281af06ce300d8bd01f3fed893f0765e68ac61cd4288' ;;
    25.12.4:aarch64_generic) digest='85b65c5835301e9feb7bebaedaf00b12d7720285d7658117f683976e93e47f7d' ;;
    25.12.5:aarch64_generic) digest='8976ac84e5e190878281d76296615817081fb7d84a4097810c8d7b6364b08aa5' ;;
    25.12.5:arm_cortex-a15_neon-vfpv4) digest='1bb8279c1d05da8ff683431124e9f4bd5cd50ae894285d92ed9d0a337c1b5b20' ;;
    25.12.5:i386_pentium4) digest='0bfc5f18a4c36d8cf2bc1b47995293695850f5f2856e42633365fb8de7b21017' ;;
    25.12.5:x86_64) digest='ed42545d4ed3bd8979caf4b596bd71025c275b162dca6d48777499915822daf2' ;;
    25.12.6:aarch64_generic) digest='67ab1614a8aebf1c1763c45e1bd25edcc9ce522587a4ca3c2a84ab951a6c0bc4' ;;
    25.12.6:x86_64) digest='fc186dd9a2f33b94017347580e23515a6e3949791065945376e8cc2060d4b387' ;;
    *)
        case "$(uname -m):$arch" in
        i?86:i386*|i?86:386|i?86:x86|x86_64:i386*|x86_64:386|x86_64:x86) digest='a68440ff501455cf7a6d1aca9b584d994cad0ebcb4f3044650daace3c6747266' ;;
        x86_64:x86_64|x86_64:amd64) digest='e6b2f715a57a517b6d9ec6bb7db2f84d6cc822ef720b90f8b36666fcdcbd91b1' ;;
        aarch64:aarch64_*|aarch64:aarch64|aarch64:arm64) digest='47443b54839d69e7e48faa0cfb242e68636d3461ec14bdd775c5366362717a96' ;;
        armv[5-8]*:arm_arm926*|armv[5-8]*:arm_xscale*|armv[5-8]*:arm_fa526*|armv[5-8]*:armv5) digest='e48c2e7739182c198c5bff4fcc7d420426cc7f64f9570b7e62c8324d0016e774' ;;
        armv[678]*:arm_arm1176*|armv[678]*:arm_mpcore*|armv[678]*:armv6) digest='1c1495f535d9b3f5331590727f9557f39e97fc26a84db4941e7c8fe4b3c8e6c3' ;;
        armv[78]*:arm_cortex-a*|armv[78]*:armv7) digest='b6de285741f8ac823df17589e13780e13ea116ede5ad9dc27e94d8cb3a7d5f05' ;;
        mips*:mips_*|mips*:mips) digest='961d9efd01f8c667e010ffdf496963f051f437b04abcdc6bb08db8dd81c5e283' ;;
        mips*:mipsel_*|mips*:mipsle) digest='a154798d3955687b8dbacd6f6a6c94dd406d5b11e531525d4807e255f9278213' ;;
        *) fail 'для процессора этого роутера пока нет подписанной сборки Luch' ;;
        esac ;;
esac
tmp=$(mktemp /tmp/luch-bootstrap.XXXXXX) || fail 'не удалось создать временный файл'
trap 'exit 1' 1 2 3 15
retry() { attempts=$1; shift; delay=2; while ! "$@"; do attempts=$((attempts - 1)); [ "$attempts" -gt 0 ] || return 1; sleep "$delay"; delay=$((delay * 2)); done; }
url='https://github.com/LuchWRT/LuchWrt/releases/download/v1.3.1/bootstrap-'$digest'.sh'
# Download through verified HTTPS. Old OpenWrt wget may have no SSL support;
# install HTTPS support through the existing system feeds and signature policy.
# No feed URLs, trust keys or signature settings are changed here.
ensure_checksum() {
    if command -v sha256sum >/dev/null 2>&1 && sha256sum /dev/null >> "$log" 2>&1; then
        return 0
    fi
    if command -v busybox >/dev/null 2>&1 && busybox sha256sum /dev/null >> "$log" 2>&1; then
        sha256sum() { busybox sha256sum "$@"; }
        return 0
    fi
    printf 'Luch VPN: устанавливаю SHA256 из системных пакетов...\n'
    if command -v apk >/dev/null 2>&1; then
        retry 3 apk update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 apk add coreutils-sha256sum >> "$log" 2>&1 || return 1
    elif command -v opkg >/dev/null 2>&1; then
        retry 3 opkg update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 opkg install coreutils-sha256sum >> "$log" 2>&1 || return 1
    else
        printf 'не найден системный менеджер пакетов для установки SHA256\n' >> "$log"
        return 1
    fi
    if command -v sha256sum >/dev/null 2>&1 && sha256sum /dev/null >> "$log" 2>&1; then
        return 0
    fi
    printf 'после установки coreutils-sha256sum команда SHA256 недоступна или не работает\n' >> "$log"
    return 1
}
download_with_limit() {
    if [ "$download_limit" -gt 0 ]; then
        (ulimit -f "$download_limit"; "$@")
    else
        "$@"
    fi
}
download_https() {
    download_file=$1
    download_url=$2
    download_limit=${3:-0}
    case "$download_limit" in ''|*[!0-9]*) return 1 ;; esac
    if command -v curl >/dev/null 2>&1; then
        download_with_limit retry 3 curl --fail --location --max-time 60 --output "$download_file" "$download_url" >> "$log" 2>&1 && return 0
    elif command -v wget >/dev/null 2>&1; then
        download_with_limit retry 3 wget -T 60 -q -O "$download_file" "$download_url" >> "$log" 2>&1 && return 0
    fi
    printf 'Luch VPN: устанавливаю поддержку HTTPS из системных пакетов...\n'
    if command -v apk >/dev/null 2>&1; then
        retry 3 apk update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 apk add curl ca-certificates ca-bundle >> "$log" 2>&1 || return 1
    elif command -v opkg >/dev/null 2>&1; then
        retry 3 opkg update >> "$log" 2>&1 || printf 'Luch VPN: каталог пакетов обновлён не полностью; пробую доступные пакеты.\n'
        retry 3 opkg install curl ca-certificates ca-bundle >> "$log" 2>&1 || return 1
    else
        return 1
    fi
    command -v curl >/dev/null 2>&1 || return 1
    download_with_limit retry 3 curl --fail --location --max-time 60 --output "$download_file" "$download_url" >> "$log" 2>&1
}

download_https "$tmp" "$url" 256 || fail 'не удалось загрузить установщик по HTTPS'
ensure_checksum || fail 'не удалось установить средство проверки SHA-256'
actual=$(sha256sum "$tmp") || fail 'не удалось проверить установщик'
actual=${actual%% *}
[ "$actual" = "$digest" ] || fail 'установщик не прошёл проверку целостности'
rm -f "$log"
log=''
sh "$tmp"
