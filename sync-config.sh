#!/bin/bash

# 同步配置文件脚本
# 这个脚本会将 ~/.config/ 和 ~/ 中的配置文件更新到 dotfiles 仓库
# ~/.config/<name> → config/<name>
# ~/<name>          → home/<name>   (name 以 . 开头，如 .pi)
#
# pi-agent（~/.pi）只同步配置类内容（extensions/ skills/ themes/ guard-allowlist 等）：
# 会话记录、API key、模型缓存、本机设置等设备私有数据一律不同步，
# 规则见 pi_excluded()（与仓库根 .gitignore、home/.pi/.gitignore 保持一致）。

set -e

echo "开始同步配置文件到 dotfiles 仓库..."

# 进入 dotfiles 目录
cd "$(dirname "$0")"

# ~/.config/ 下的配置目录
CONFIG_DIRS=("kitty" "mpv" "neovide" "nvim" "fish" "aerospace" "sketchybar" "yazi" "figlet" "bat" "niri" "quickshell" "clavis" "vscode" "cava" "imv" "zellij")

# ~/ 下的配置（以 . 开头的文件/目录）
HOME_DIRS=(".pi")

# pi-agent 中「不同步」的路径（相对 ~/.pi）。
# 返回 0 表示跳过；与 restore-config.sh 中的同名函数、两处 .gitignore 保持一致。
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

# 镜像 $1 → $2，跳过 pi_excluded() 命中的路径
sync_pi_tree() {
    local src="$1" dest="$2" path rel
    while IFS= read -r -d '' path; do
        rel="${path#"$src"/}"
        if pi_excluded "$rel"; then
            continue
        fi
        mkdir -p "$dest/$(dirname "$rel")"
        cp -a "$path" "$dest/$rel"
    done < <(find "$src" -mindepth 1 \( -type f -o -type l \) -print0)
}

# ── 同步 ~/.config/ ──
for dir in "${CONFIG_DIRS[@]}"; do
    echo "同步 ~/.config/$dir ..."

    if [ ! -d "$HOME/.config/$dir" ]; then
        echo "⚠ 警告: ~/.config/$dir 不存在，跳过同步（保留仓库内 config/$dir）"
        continue
    fi

    # 源存在才清空目标，避免源缺失时误删仓库内容
    if [ -d "config/$dir" ]; then
        rm -rf "config/$dir"
    fi

    cp -r "$HOME/.config/$dir/." "config/$dir/"
    # 从 git 恢复 .gitignore（源目录可能没有）
    git checkout -- "config/$dir/.gitignore" 2>/dev/null || true
    echo "✓ config/$dir 同步完成"
done

# ── 同步 ~/ ──
for name in "${HOME_DIRS[@]}"; do
    echo "同步 ~/$name ..."

    if [ ! -e "$HOME/$name" ]; then
        echo "⚠ 警告: ~/$name 不存在，跳过同步（保留仓库内 home/$name）"
        continue
    fi

    if [ -e "home/$name" ] || [ -d "home/$name" ]; then
        rm -rf "home/$name"
    fi
    mkdir -p "home/$name"

    if [ "$name" = ".pi" ]; then
        sync_pi_tree "$HOME/$name" "home/$name"
        echo "✓ home/$name 同步完成（已跳过 sessions / auth.json / byok.json / settings.json 等私有数据）"
    else
        cp -r "$HOME/$name/." "home/$name/"
        echo "✓ home/$name 同步完成"
    fi

    # 从 git 恢复 .gitignore（源目录可能没有）
    git checkout -- "home/$name/.gitignore" 2>/dev/null || true
done

# 清理可能的嵌入 git 仓库
echo "清理嵌入的 git 仓库..."
find . -name ".git" -type d -not -path "./.git" -exec rm -rf {} + 2>/dev/null || true

# Git 操作
echo "检查 Git 状态..."
if [ -z "$(git status --porcelain)" ]; then
    echo "没有检测到配置文件变更"
else
    echo "检测到配置文件变更，正在提交..."
    git add .

    # 生成提交信息
    TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
    git commit -m "更新配置文件 - $TIMESTAMP

自动同步 ~/.config/ 和 ~/ 中的配置文件到 dotfiles 仓库"

    echo "提交完成！"

    # 询问是否推送到远程仓库
    read -p "是否推送到 GitHub? (Y/n): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Nn]$ ]]; then
        echo "跳过推送，你可以稍后手动运行 'git push'"
    else
        echo "推送到远程仓库..."
        git push
        echo "✓ 推送完成！"
    fi
fi

echo "配置文件同步完成！"
