# GloveLink

Экспериментальный VR-стриминг с iPad Pro на Quest 3. Шлем передаёт позы глаз и контроллеров. iPad рисует тестовую сцену в Metal и отправляет стереопару через VideoToolbox и UDP. Клиент использует MediaCodec и OpenXR.

| Каталог | Содержимое |
|---|---|
| usb | Прямое соединение USB-C через CDC-NCM, версия 0.2 |
| wifi | Прототип с ручным вводом IPv4, версия 0.1 |
| diagnostics | Тесты Metal, Vulkan, HEVC, H.264 и памяти |

## Прямое подключение

Проверено на Quest 3 v206 и iPad Pro M5 с iPadOS 27. Команды меняют режим USB и сохраняют адрес usb0. После первой команды дождитесь повторного подключения ADB.

```sh
adb shell svc usb setFunctions ncm
adb wait-for-device
adb shell cmd ethernet set-ip-configuration usb0 static 169.254.77.2/16
adb shell svc usb setScreenUnlockedFunctions ncm
```

Соедините устройства кабелем USB-C с передачей данных. На iPad дождитесь адреса Ethernet 169.254.x.x или задайте 169.254.77.1 с маской 255.255.0.0 без шлюза. Откройте клиент на шлеме, затем хост на iPad. Разрешите локальную сеть. Порт UDP 48480. Wi-Fi для USB-версии не нужен. Поток не шифруется, используйте доверенную сеть.

Для возврата к DHCP и стандартному режиму USB на тестовой конфигурации выполните через ADB:

```sh
adb shell cmd ethernet set-ip-configuration usb0 dhcp
adb shell svc usb setScreenUnlockedFunctions
adb shell svc usb setFunctions
```

## Сборка на Mac

Нужны Xcode с iPhoneOS SDK, Python 3 и zip. Результаты в dist. IPA требуется подписать своим профилем.

```sh
bash build.sh usb
bash build.sh wifi
bash build.sh diagnostics
bash build.sh usb quest
bash build.sh wifi quest
```

Для диагностики распакуйте [MoltenVK iOS 1.4.2](https://github.com/KhronosGroup/MoltenVK/releases/tag/v1.4.2) в diagnostics так, чтобы существовал diagnostics/MoltenVK/MoltenVK/include. Права памяти приведены в dist/Memory.entitlements после сборки диагностики.

Для APK нужны JDK и следующие каталоги или символьные ссылки внутри usb либо wifi:

- android-15 — Android Build Tools 35.0.0 с aapt2, d8 и apksigner
- android-35 — Android SDK Platform 35 с android.jar
- android-ndk-r27c — NDK r27c для macOS
- xr — распакованный [OpenXR Loader 1.1.54 AAR](https://repo.maven.apache.org/maven2/org/khronos/openxr/openxr_loader_for_android/1.1.54/openxr_loader_for_android-1.1.54.aar)

Обе версии Quest используют один package ID. Скрипт создаёт локальный debug.jks. Для обновления поверх установленной версии нужен тот же ключ. Ключи и готовые сборки исключены из Git.

## Что измеряем

Поза → текстура измеряется на Quest до композиции. При отправке 90 кадров/с в тесте USB цикл OpenXR работал примерно на 72 Гц. Для проверки 90 Гц нужно добавить выбор частоты дисплея и измерить фактическую частоту. Потери оцениваются по полученным фрагментам. Для сравнения транспортов используйте одинаковые настройки сцены и кодера.

Пока реализована синтетическая сцена. Интеграция Klepton и запуск Alyx остаются отдельной задачей.
