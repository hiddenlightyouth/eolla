#!/bin/sh
# Xcode Cloud가 xcodebuild 바로 전에 부른다.
# Firebase 설정 파일(eolla/GoogleService-Info.plist)은 저장소에 올리지 않으므로(나중에 공개할 저장소),
# Xcode Cloud 워크플로의 비밀 환경 변수 GOOGLE_SERVICE_INFO_PLIST_BASE64(파일을 base64로 바꾼 값)에서 만든다.
# 값이 없으면 사용 통계가 꺼진 앱이 되므로 App Store에 올리는 아카이브는 멈춘다. 다른 빌드는 경고만 남긴다.
set -eu

target="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "$0")/.." && pwd)}/eolla/GoogleService-Info.plist"

if [ -n "${GOOGLE_SERVICE_INFO_PLIST_BASE64:-}" ]; then
    printf '%s' "$GOOGLE_SERVICE_INFO_PLIST_BASE64" | base64 --decode > "$target"
    plutil -lint "$target" > /dev/null
    echo "GoogleService-Info.plist를 만들었습니다."
elif [ "${CI_XCODEBUILD_ACTION:-}" = "archive" ]; then
    echo "error: GOOGLE_SERVICE_INFO_PLIST_BASE64 환경 변수가 없습니다. 사용 통계 없이 출시되지 않도록 아카이브를 멈춥니다." >&2
    exit 1
else
    echo "warning: GOOGLE_SERVICE_INFO_PLIST_BASE64 환경 변수가 없어 사용 통계가 꺼진 빌드입니다."
fi
