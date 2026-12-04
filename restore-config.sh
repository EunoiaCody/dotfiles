#!/bin/bash

# 还原配置文件脚本（带本地备份，存在 .bak 先删除再备份）
# 将 dotfiles 仓库中的配置文件恢复到 ~/.config/ 和 ~/
# config/<name> → ~/.config/<name>
# home/<name>   → ~/<name>   (name 以 . 开头，如 .pi)
#
# pi-agent（~/.pi）采用「合并式还原」：只覆盖仓库中保存的配置类内容
# （extensions/ skills/ themes/ guard-allowlist 等），
# 本机的会话记录、API key、模型缓存、设置等设备私有数据原样保留。

set -e

echo "从 GitHub 拉取配置文件..."

git pull

echo "开始还原配置文件 ..."

cd "$(dirname "$0")"

# ~/.config/ 下的配置目录
CONFIG_DIRS=("kitty" "mpv" "neovide" "nvim" "fish" "aerospace" "sketchybar" "yazi" "figlet" "bat" "niri" "quickshell" "clavis" "vscode" "cava" "imv" "zellij")

# ~/ 下的配置（以 . 开头的文件/目录）
HOME_DIRS=(".pi")

# pi-agent 中「由仓库管理」以外的路径（相对 ~/.pi），这些不会被还原、也不会被删除。
# 返回 0 表示属于本机私有数据；与 sync-config.sh 中的同名函数保持一致。
pi_excluded() {
    case "$1" in
        plan|plan/*) return 0 ;;                                        # pi 计划/工作文件
        .pi|.pi/*) return 0 ;;                                          # 历史遗留的嵌套副本
        agent/sessions|agent/sessions/*) return 0 ;;                    # 会话记录
        agent/auth.json) return 0 ;;                                    # 登录凭证（OAuth/API key）
        agent/byok.json*) return 0 ;;                                   # 自带 API key（含 .bak）
        agent/models.json) return 0 ;;                                  # 自定义供应商（可能含 apiKey）
        agent/models-store.json) return 0 ;;                            # 模型缓存
        agent/settings.json*) return 0 ;;                               # 本机设置（主题/默认模型/命令）
        agent/git|agent/git/*|agent/npm|agent/npm/*) return 0 ;;        # `pi install` 下来的包
        *.bak|*.bak-*) return 0 ;;                                       # 各类备份文件
    esac
    return 1
}

# 合并式还原：$1 → $2，被覆盖的旧文件先备份到 $3；
# 本机独有（仓库里没有）的文件与 pi_excluded() 命中的路径保持不动。
restore_pi_tree() {
    local src="$1" dest="$2" bak="$3" path rel count=0
    mkdir -p "$dest"
    rm -rf "$bak"

    while IFS= read -r -d '' path; do
        rel="${path#"$src"/}"
        if pi_excluded "$rel"; then
            continue
        fi

        if [ -e "$dest/$rel" ]; then
            mkdir -p "$bak/$(dirname "$rel")"
            cp -a "$dest/$rel" "$bak/$rel"
            count=$((count + 1))
        fi

        mkdir -p "$dest/$(dirname "$rel")"
        cp -a "$src/$rel" "$dest/$rel"
    done < <(find "$src" -mindepth 1 \( -type f -o -type l \) -print0)

    if [ "$count" -gt 0 ]; then
        echo "→ 已备份 $count 个将被覆盖的文件到 $bak"
    else
        rmdir "$bak" 2>/dev/null || true
    fi
}

# ── 还原 ~/.config/ ──
for dir in "${CONFIG_DIRS[@]}"; do
    SRC="config/$dir"
    DEST="$HOME/.config/$dir"
    BAK="$DEST.bak"

    echo "处理 ~/.config/$dir ..."

    if [ ! -d "$SRC" ]; then
        echo "⚠ 警告: dotfiles 仓库下未找到 $SRC，跳过还原"
        continue
    fi

    if [ -d "$DEST" ]; then
        if [ -d "$BAK" ]; then
            echo "→ 检测到 $BAK 已存在，先删除"
            rm -rf "$BAK"
        fi
        echo "→ 备份 $DEST 为 $BAK"
        mv "$DEST" "$BAK"
    fi

    cp -r "$SRC" "$DEST"
    echo "✓ ~/.config/$dir 还原完成"
done

# ── 还原 ~/ ──
for name in "${HOME_DIRS[@]}"; do
    SRC="home/$name"
    DEST="$HOME/$name"
    BAK="$DEST.bak"

    echo "处理 ~/$name ..."

    if [ ! -e "$SRC" ] && [ ! -d "$SRC" ]; then
        echo "⚠ 警告: dotfiles 仓库下未找到 $SRC，跳过还原"
        continue
    fi

    if [ "$name" = ".pi" ]; then
        # 合并式还原：保留本机 sessions / auth.json / byok.json 等私有数据
        restore_pi_tree "$SRC" "$DEST" "$BAK"
        echo "✓ ~/$name 还原完成（已保留本机会话、API key 与设置）"
        continue
    fi

    if [ -e "$DEST" ] || [ -d "$DEST" ]; then
        if [ -e "$BAK" ] || [ -d "$BAK" ]; then
            echo "→ 检测到 $BAK 已存在，先删除"
            rm -rf "$BAK"
        fi
        echo "→ 备份 $DEST 为 $BAK"
        mv "$DEST" "$BAK"
    fi

    cp -r "$SRC" "$DEST"
    echo "✓ ~/$name 还原完成"
done

echo "全部配置文件还原完成！"
