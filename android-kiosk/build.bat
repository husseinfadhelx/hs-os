@echo off
rem Set these to your own JDK 8, Android SDK and Gradle 5.6.4 paths
set JAVA_HOME=C:\path\to\jdk8
set ANDROID_HOME=C:\path\to\android-sdk
set PATH=%JAVA_HOME%\bin;%PATH%
cd /d %~dp0
echo === Building HS OS APK ===
gradle assembleDebug --no-daemon 2>&1
echo === BUILD DONE ===
