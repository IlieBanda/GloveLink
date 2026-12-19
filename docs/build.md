# Сборка 0.9

[GloveLink](../README.md) / macOS на Apple Silicon

Запускайте команды из корня репозитория. Результаты находятся в `dist/`. Для проверки алгоритма выбора частоты достаточно C-компилятора.

```sh
bash build.sh test
```

## Quest 3

В каталоге `quest/` подготовьте следующие каталоги или символьные ссылки.

| Путь | Зависимость |
|---|---|
| `android-15` | Android Build Tools 35.0.0 |
| `android-35` | SDK Platform 35 с android.jar |
| `android-ndk-r27c` | Android NDK r27c |
| `xr` | Распакованный [OpenXR Loader 1.1.54](https://repo.maven.apache.org/maven2/org/khronos/openxr/openxr_loader_for_android/1.1.54/openxr_loader_for_android-1.1.54.aar) |

Нужны JDK, zip и для установки Android Platform Tools. Чтобы обновить установленный клиент, используйте прежний локальный ключ `quest/debug.jks`. При первом запуске без ключа скрипт создаёт отладочный ключ.

```sh
bash build.sh quest
adb -d install -r dist/GloveLink-Quest-USB-0.9.apk
```

## iPad

Скрипт собирает приложение из **подготовленного локального окружения**. Чистого клона для генерации IPA недостаточно. Для разработки использовались Xcode 27.3 и целевая версия iPadOS 18.0.

1. В корне подготовьте [glovebox](https://github.com/glovebox-vr/glovebox/tree/521e6a68d496768624c4fff17ba3be7d738fc7ef) и [MoltenVK](https://github.com/KhronosGroup/MoltenVK/releases/tag/v1.4.2). Путь к заголовкам должен быть `MoltenVK/MoltenVK/include`.
2. Нужны iOS arm64 сборки Klepton и klalyx в `glovebox/klepton/build/ipad`, LuaJIT в `glovebox/src/LuaJIT/src` и SteamLauncherKit с CSteamSupport по путям из [flags.sh](../ipad/flags.sh). Библиотеки visionOS для этой цели не подходят.
3. Подготовьте `ipad/Payload/GloveLink.app` из собственной локальной сборки. Внутри нужны `Frameworks` с преобразованными модулями игры, системными библиотеками, MoltenVK, SDL2 и SDL3, а также `sysroot`, `alyx-demo` и `alyx.foz`. Подготовка этих компонентов пока остаётся отдельным локальным этапом.
4. Выполните сборку и подпишите IPA вместе со всеми вложенными фреймворками своим профилем. Сохраните идентификатор `dev.glovelink.alyx` для обновления поверх предыдущей версии.

```sh
bash build.sh ipad
```

Проверочная подпись применяется к временной копии. Итоговый файл `dist/GloveLink-iPad-0.9-unsigned.ipa` требует подписи для установки. Храните его локально вместе с игровыми файлами.
