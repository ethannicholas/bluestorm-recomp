#!/bin/sh
# Package Wave Race for Android. Linux/macOS counterpart of package-apk.ps1.
#
#   ./build-android.sh                 # builds the native libraries and harnesses
#   ./package-apk.sh                   # flat phone/tablet APK (default)
#   ./package-apk.sh --vr              # Quest/OpenXR headset APK
#   ./package-apk.sh --install         # package, install and push the disc image
#   ./package-apk.sh --iso path/to.iso # use an image outside rom/
set -e
cd "$(dirname "$0")"

APP=flat
INSTALL=
ISO=
usage() {
    sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
}
while [ $# -gt 0 ]; do
    case "$1" in
        --vr) APP=vr; shift ;;
        --flat) APP=flat; shift ;;
        --install) INSTALL=--install; shift ;;
        --iso)
            [ $# -ge 2 ] || usage
            ISO=$2
            shift 2
            ;;
        -h|--help) usage ;;
        *) echo "unknown option: $1" >&2; usage ;;
    esac
done

if [ -n "$ISO" ]; then
    exec ./gcn-recomp/tools/package-apk.sh --name waverace --title 'Wave Race' \
        --app "$APP" $INSTALL --iso "$ISO"
fi
exec ./gcn-recomp/tools/package-apk.sh --name waverace --title 'Wave Race' \
    --app "$APP" $INSTALL
