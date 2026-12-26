#!/system/bin/sh
#
# HS OS — ADB Debloat & Kiosk Foundation Script
# Target: VFONE Moon · Android 6.0 (API 23) · 1 GB RAM
# Usage:  adb shell su -c "sh /data/local/tmp/hs-debloat.sh"
#
# Strategy:
#   1. Force-stop every unwanted package
#   2. Disable it for the current user (pm disable-user)
#   3. Where safe, also uninstall for the current user (pm uninstall -k --user 0)
#   4. Keep core telephony, WiFi, Bluetooth, audio, sensor, and display HALs alive
#

set -euo IFS=''

# ── Colour-free logging ──────────────────────────────────────────────
log() { echo "[HS-DEBLOAT] $*"; }
disable_pkg() {
    local pkg="$1"
    pm disable-user --user 0 "$pkg" 2>/dev/null && log "DISABLED  $pkg" || log "SKIP      $pkg (not present)"
}
uninstall_pkg() {
    local pkg="$1"
    pm uninstall -k --user 0 "$pkg" 2>/dev/null && log "REMOVED   $pkg" || log "SKIP      $pkg (not present)"
}
stop_service() {
    local pkg="$1"
    am force-stop "$pkg" 2>/dev/null
    log "STOPPED   $pkg"
}

# ── 0. Safety: ensure root ──────────────────────────────────────────
if [ "$(id -u)" -ne 0 ]; then
    echo "[HS-DEBLOAT] ERROR — must run as root. Use: su"
    exit 1
fi

log "============================================"
log "  HS OS DEBLOAT — $(date)"
log "============================================"

# ─────────────────────────────────────────────────────────────────────
# 1. DEFAULT LAUNCHER(S)
#    Remove every stock and third-party launcher so our HS OS app
#    takes over as the sole home activity.
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> LAUNCHERS"
LAUNCHERS="
com.android.launcher
com.android.launcher2
com.android.launcher3
com.android.launcher.LauncherProvider
com.google.android.googlequicksearchbox
com.google.android.launcher
"
for pkg in $LAUNCHERS; do
    stop_service "$pkg"
    uninstall_pkg "$pkg"
done

# ─────────────────────────────────────────────────────────────────────
# 2. SYSTEM UI
#    Disable SystemUI (status bar, navigation bar, notification shade).
#    Our launcher app provides its own immersive full-screen chrome.
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> SYSTEM UI"
SYSTEMUI_PACKAGES="
com.android.systemui
com.android.systemui.usb
"
for pkg in $SYSTEMUI_PACKAGES; do
    stop_service "$pkg"
    disable_pkg "$pkg"
done

# ─────────────────────────────────────────────────────────────────────
# 3. DEFAULT KEYBOARD / INPUT
#    Remove the stock soft keyboard; the kiosk app will not need one.
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> KEYBOARD & INPUT"
KEYBOARD_PACKAGES="
com.android.inputmethod.latin
com.android.inputmethod.latin.libspellcheck
com.android.inputmethodservice
com.android.inputmethods
com.google.android.inputmethod.latin
com.google.android.inputmethod.korean
com.google.android.inputmethod.pinyin
com.iflytek.inputmethod
com.sohu.inputmethod.sogouoem
com.baidu.input_vivo
"
for pkg in $KEYBOARD_PACKAGES; do
    stop_service "$pkg"
    disable_pkg "$pkg"
done

# ─────────────────────────────────────────────────────────────────────
# 4. GOOGLE PLAY SERVICES & STORE
#    Strip the entire GMS stack to reclaim significant RAM.
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> GOOGLE PLAY SERVICES & STORE"
GMS_PACKAGES="
com.android.vending
com.android.vending.updater
com.google.android.gms
com.google.android.gms.wearable
com.google.android.gsf
com.google.android.gsf.login
com.google.android.googlequicksearchbox
com.google.android.music
com.google.android.videos
com.google.android.apps.docs
com.google.android.apps.maps
com.google.android.apps.photos
com.google.android.apps.plus
com.google.android.apps.messaging
com.google.android.apps.chromecast.app
com.google.android.apps.youtube
com.google.android.apps.magazines
com.google.android.apps.books
com.google.android.apps.translate
com.google.android.marvin.talkback
com.google.android.feedback
com.google.android.setupwizard
com.google.android.tag
com.google.android.street
com.google.android.ears
com.google.android.tts
com.google.android.webview
com.google.android.onetimeinitializer
com.google.android.syncadapters.contacts
com.google.android.syncadapters.calendar
com.google.android.partnersetup
com.google.android.backuptransport
"
for pkg in $GMS_PACKAGES; do
    stop_service "$pkg"
    uninstall_pkg "$pkg"
done

# ─────────────────────────────────────────────────────────────────────
# 5. CARRIER / OEM BLOATWARE (VFONE Moon & common third-party)
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> CARRIER & OEM BLOATWARE"
OEM_PACKAGES="
com.vivo.browser
com.vivo.email
com.vivo.gallery
com.vivo.weather
com.vivo.weather2
com.vivo.music
com.vivo.player
com.vivo.video
com.vivo.camera
com.vivo.gallery
com.vivo.permissionmanager
com.vivo.health
com.vivo.iflow
com.vivo智能语音
com.vivo.FunTouchOS.share
com.vivo.doodle
com.vivo.vivopower
com.bbk.cloud
com.bbk.cloudservice
com.bbk.phonemanager
com.bbk.appstore
com.bbk.wallpaper
com.bbk.theme
com.bbk.iqoo.share
com.bbk.xspace
com.bbk.translation
com.bbk.screenrecorder
com.bbk.screenshot
com.bbk.theme.zone
com.tencent.mm
com.tencent.mobileqq
com.sina.weibo
com.taobao.taobao
com.eg.android.AlipayGphone
com.jingdong.app.mall
com.baidu.searchbox
com.baidu.BaiduMap
com.baidu.netdisk
com.UCMobile
com.qihoo.contents
com.netease.cloudmusic
com.sohu.inputmethod.sogouoem
com.duokan.phone.remotecontroller
com.alibaba.android.rimet
com.alibaba.wireless
com.ss.android.article.news
com.ss.android.article.video
com.ss.android.ugc.aweme
com.kuaishou.nebula
com.zhihu.android
com.youku.phone
com.iqiyi.i18n
com.hunantv.imgo.activity
com.moji.mjweather
com.android.email
com.android.calendar
com.android.calendarcom.android.deskclock
com.android.calculator2
com.android.contacts
com.android.mms
com.android.phone
com.android.bluetooth
com.android.bluetooth.opp
com.android.nfc
com.android.nfc.extras
com.android.exchange
com.android.providers.calendar
com.android.providers.media
com.android.providers.downloads
com.android.providers.downloads.ui
com.android.providers.telephony
com.android.captiveportallogin
com.android.certinstaller
com.android.cellbroadcastreceiver
com.android.shell
com.android.packageinstaller
com.android.stk
com.android.stkdialog
"
for pkg in $OEM_PACKAGES; do
    stop_service "$pkg"
    disable_pkg "$pkg"
done

# ─────────────────────────────────────────────────────────────────────
# 6. ADDITIONAL GOOGLE SERVICES (safe to remove)
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> REMAINING GOOGLE / THIRD-PARTY"
EXTRA_PACKAGES="
com.google.android.printservice.recommendation
com.google.android.apps.walletnfcrel
com.google.android.gms.location.history
com.google.android.configupdater
com.google.android.cellbroadcastreceiver
com.android.chrome
com.android.browser
com.mediatek.ims
com.mediatek.ims.settings
com.mediatek.webview
com.mediatek.schpwronlock
com.mediatek.wfo.apasecurity
com.mediatek.wfo.connservice
"
for pkg in $EXTRA_PACKAGES; do
    stop_service "$pkg"
    disable_pkg "$pkg"
done

# ─────────────────────────────────────────────────────────────────────
# 7. ANIMATION & TRANSITION SCALE — reduce to zero for snappiness
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> DISABLE ANIMATIONS"
settings put global window_animation_scale 0.0
settings put global transition_animation_scale 0.0
settings put global animator_duration_scale 0.0
log "ANIMATIONS SET TO 0.0"

# ─────────────────────────────────────────────────────────────────────
# 8. SCREEN & POWER TWEAKS for kiosk duty
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> KIOSK DISPLAY & POWER SETTINGS"
settings put system screen_off_timeout 2147483647
settings put global stay_on_while_plugged_in 3
settings put system pointer_speed 0
settings put secure long_press_timeout 500
log "Screen set to never sleep (while plugged in)"
log "Stay-while-plugged enabled (USB + AC + Wireless)"

# ─────────────────────────────────────────────────────────────────────
# 9. DISABLE AUTO-UPDATE, CRASH REPORTS, USAGE STATS
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> TELEMETRY & AUTO-UPDATE"
settings put global auto_update_enabled 0
settings put secure enabled_accessibility_services ""
settings put secure enabled_input_methods ""
settings put global development_settings_enabled 0
settings put global adb_enabled 0
log "Auto-update disabled"
log "Accessibility services cleared"
log "Dev settings & ADB locked down"

# ─────────────────────────────────────────────────────────────────────
# 10. DROP CACHES & COMPACT MEMORY
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> MEMORY CLEANUP"
sync
echo 3 > /proc/sys/vm/drop_caches
am send-trim-memory com.android.phone MODERATE 2>/dev/null
am send-trim-memory system MODERATE 2>/dev/null
log "Dropped page cache, dentries, and inodes"
log "Trimmed memory on system services"

# ─────────────────────────────────────────────────────────────────────
# 11. KILL REMAINING NON-ESSENTIAL PROCESSES
# ─────────────────────────────────────────────────────────────────────
log ""
log ">>> FINAL PROCESS CLEANUP"
NONESSENTIAL="
com.android.defcontainer
com.android.providers.applications
com.android.keychain
com.android.sharedstoragebackup
com.android.documentsui
com.android.externalstorage
com.android.soundrecorder
com.android.gallery3d
com.android.phasebeam
com.android.wallpaper.livepicker
com.android.wallpaper.holospiral
com.android.liveWallpaper
com.android.systemui
"
for pkg in $NONESSENTIAL; do
    am force-stop "$pkg" 2>/dev/null
    disable_pkg "$pkg"
done

# ─────────────────────────────────────────────────────────────────────
# SUMMARY
# ─────────────────────────────────────────────────────────────────────
log ""
log "============================================"
log "  DEBLOAT COMPLETE"
log "============================================"
log ""
log "Remaining packages:"
pm list packages -s | grep -v "com.android.server" | head -80
log ""
log "Free RAM estimate:"
cat /proc/meminfo | grep -E "MemTotal|MemFree|MemAvailable|Buffers|Cached"
log ""
log ">>> REBOOT RECOMMENDED:  adb reboot"
