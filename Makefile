SHELL := /bin/bash
VERSION := $(shell /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' app/Info.plist 2>/dev/null || echo dev)

.PHONY: help install app app-universal icon dmg dmg-full env-export env-import uninstall clean

help:
	@echo "pdf2zh-macos $(VERSION)"
	@echo ""
	@echo "  make install        建 Python 3.12 环境并安装 App（首次约 1.2 GB 下载）"
	@echo "  make app            仅编译并安装 App 到 /Applications"
	@echo "  make app-universal  编译 arm64 + x86_64 通用二进制并安装"
	@echo "  make icon           从 app/icons/icon_source.webp 重新生成图标"
	@echo "  make dmg            生成轻量 DMG（只有 App 外壳）"
	@echo "  make dmg-full       生成自包含 DMG（内嵌运行环境，双击即装）"
	@echo "  make env-export     导出离线 Python 环境包（gzip 约 290 MB，勿上传 GitHub）"
	@echo "  make env-import     从导出的环境包恢复（需指定 FILE=...）"
	@echo "  make uninstall      卸载 App 与 CLI 软链（PURGE=1 连环境一起删）"
	@echo "  make clean          清理 build/ 与 dist/"

install:
	./scripts/install.sh

app:
	./scripts/build-app.sh

app-universal:
	UNIVERSAL=1 ./scripts/build-app.sh

icon:
	./scripts/make-icon.sh

dmg:
	./scripts/make-dmg.sh

dmg-full:
	./scripts/make-dmg.sh --with-env

env-export:
	./scripts/export-env.sh

env-import:
	@test -n "$(FILE)" || { echo "用法：make env-import FILE=dist/pdf2zh-env-arm64-py312.tar.gz"; exit 2; }
	./scripts/import-env.sh "$(FILE)"

uninstall:
	./scripts/uninstall.sh $(if $(filter 1,$(PURGE)),--purge,)

clean:
	rm -rf build dist
