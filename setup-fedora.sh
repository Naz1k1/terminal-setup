#!/usr/bin/env bash
#
# setup-fedora.sh — Fedora Workstation（带 GUI）终端环境一键部署脚本
# 包含组件：
#   - Ghostty 桌面终端（通过 COPR scottames/ghostty 安装）+ Catppuccin Mocha 配置
#   - MesloLGS NF Nerd Font 字体安装与 fc-cache 刷新
#   - Zsh + zsh-autosuggestions + zsh-syntax-highlighting
#   - Starship 提示符（Catppuccin Mocha）
#   - 现代 CLI 工具：eza, bat, fd-find, ripgrep, fzf, btop, zoxide, jq, git-delta, lazygit, tealdeer
#   - fnm + Node.js LTS（支持通过 --skip-fnm 跳过）与 Zellij（支持通过 --skip-zellij 跳过）
#
# 用法:
#   ./setup-fedora.sh                 # 执行完整安装与配置
#   ./setup-fedora.sh --dry-run       # 仅预览执行步骤，不做实际修改
#   ./setup-fedora.sh --skip-fnm      # 跳过 fnm + Node.js 安装
#   ./setup-fedora.sh --skip-zellij   # 跳过 Zellij 安装

set -euo pipefail

DRY_RUN=false
INSTALL_FNM=true
INSTALL_ZELLIJ=true

for arg in "$@"; do
    case "$arg" in
        --dry-run)     DRY_RUN=true ;;
        --skip-fnm)    INSTALL_FNM=false ;;
        --skip-zellij) INSTALL_ZELLIJ=false ;;
        *)
            echo "未知参数: $arg" >&2
            echo "用法: $0 [--dry-run] [--skip-fnm] [--skip-zellij]" >&2
            exit 1
            ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIGS_DIR="$SCRIPT_DIR/configs"
FONT_SRC_DIR="$SCRIPT_DIR/fonts"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

info()    { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[OK]${NC} $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

run_cmd() {
    if $DRY_RUN; then
        echo -e "${YELLOW}[DRY-RUN]${NC} $*"
    else
        "$@"
    fi
}

# 校验当前系统是否为 Fedora
if [[ ! -f /etc/fedora-release ]] && ! grep -qi 'fedora' /etc/os-release 2>/dev/null; then
    if $DRY_RUN; then
        warn "当前并非 Fedora 系统（仅预览 dry-run 流程）。"
    else
        error "当前脚本仅适用于 Fedora 系统。"
    fi
fi

# 检查是否需要 sudo 提权
SUDO=""
if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    SUDO="sudo"
fi

# 兼容不可变桌面系统（Silverblue / Kinoite）提醒
if command -v rpm-ostree &>/dev/null && ! command -v dnf &>/dev/null; then
    error "检测到 Fedora Atomic（rpm-ostree），请参考 README.md 使用 rpm-ostree 分层安装。"
fi

# 1. 启用 COPR 仓库（Ghostty / Starship / Zellij）
info "检查并启用所需 COPR 软件源..."
if ! command -v ghostty &>/dev/null; then
    run_cmd $SUDO dnf copr enable -y scottames/ghostty
fi
if ! command -v starship &>/dev/null; then
    run_cmd $SUDO dnf copr enable -y atim/starship
fi
if $INSTALL_ZELLIJ && ! command -v zellij &>/dev/null; then
    run_cmd $SUDO dnf copr enable -y varlad/zellij || warn "zellij COPR 启用失败，稍后将尝试 GitHub Releases"
fi

# 2. 通过 dnf 安装 Ghostty、Zsh、插件、Starship 与现代 CLI 工具
DNF_PACKAGES=(
    curl
    git
    unzip
    fontconfig
    util-linux-user
    ghostty
    zsh
    zsh-autosuggestions
    zsh-syntax-highlighting
    starship
    eza
    bat
    fd-find
    ripgrep
    fzf
    btop
    zoxide
    jq
    git-delta
    lazygit
)

info "通过 dnf 安装终端、Zsh、Starship 与 CLI 工具..."
run_cmd $SUDO dnf install -y "${DNF_PACKAGES[@]}"
success "dnf 核心软件包安装完成"

# 2.5 安装 tldr (tealdeer)：优先尝试 dnf，不可用时回退 GitHub Releases
if command -v tldr &>/dev/null; then
    success "tldr 已安装: $(tldr --version)"
else
    info "尝试安装 tealdeer (tldr)..."
    if $DRY_RUN; then
        echo -e "${YELLOW}[DRY-RUN]${NC} 尝试 dnf install -y tealdeer 或下载 tealdeer 二进制到 /usr/local/bin/tldr"
    else
        if $SUDO dnf install -y tealdeer 2>/dev/null; then
            success "tealdeer 已通过 dnf 安装"
        else
            ARCH="$(uname -m)"
            case "$ARCH" in
                x86_64|aarch64)
                    TMP_TLDR="$(mktemp -d)"
                    if curl -fsSL --max-time 20 "https://github.com/tealdeer-rs/tealdeer/releases/latest/download/tealdeer-linux-${ARCH}-musl" -o "$TMP_TLDR/tldr"; then
                        $SUDO install -m 0755 "$TMP_TLDR/tldr" /usr/local/bin/tldr
                        success "tldr (tealdeer) 已通过 GitHub Releases 安装"
                    else
                        warn "tealdeer 下载超时，已跳过（可稍后手动安装 tldr）"
                    fi
                    rm -rf "$TMP_TLDR"
                    ;;
                *)
                    warn "不支持的架构 $ARCH，跳过 tealdeer"
                    ;;
            esac
        fi
    fi
fi

# 3. 安装 MesloLGS NF 字体并刷新桌面字体缓存
FONT_DIR="$HOME/.local/share/fonts"
if [[ -d "$FONT_SRC_DIR" ]]; then
    info "安装 MesloLGS NF 字体到 $FONT_DIR..."
    run_cmd mkdir -p "$FONT_DIR"
    for ttf in "$FONT_SRC_DIR"/*.ttf; do
        [[ -f "$ttf" ]] && run_cmd cp "$ttf" "$FONT_DIR/"
    done
    if command -v fc-cache &>/dev/null || $DRY_RUN; then
        run_cmd fc-cache -fv "$FONT_DIR"
    fi
    success "MesloLGS NF 字体安装完成"
else
    warn "未找到 $FONT_SRC_DIR 目录，跳过字体复制"
fi

# 4. 安装 fnm + Node.js LTS（可选）
if $INSTALL_FNM; then
    if command -v fnm &>/dev/null; then
        success "fnm 已安装: $(fnm --version)"
    else
        info "安装 fnm..."
        if $DRY_RUN; then
            echo -e "${YELLOW}[DRY-RUN]${NC} 下载并安装 fnm 到 /usr/local/bin/fnm"
        else
            TMP_FNM="$(mktemp -d)"
            curl -fsSL "https://github.com/Schniz/fnm/releases/latest/download/fnm-linux.zip" -o "$TMP_FNM/fnm.zip"
            unzip -oq "$TMP_FNM/fnm.zip" -d "$TMP_FNM/bin"
            $SUDO install -m 0755 "$TMP_FNM/bin/fnm" /usr/local/bin/fnm
            rm -rf "$TMP_FNM"
            success "fnm 安装完成"
        fi
    fi

    if ! $DRY_RUN && command -v fnm &>/dev/null; then
        eval "$(fnm env --use-on-cd --shell bash)"
        if ! fnm list 2>/dev/null | grep -q lts; then
            info "通过 fnm 安装 Node.js LTS..."
            fnm install --lts
            fnm default lts-latest
            fnm use lts-latest
            success "Node.js LTS 安装完成: $(node -v)"
        else
            success "Node.js LTS 已存在"
        fi
    elif $DRY_RUN; then
        echo -e "${YELLOW}[DRY-RUN]${NC} fnm install --lts && fnm default lts-latest"
    fi
fi

# 5. 安装 Zellij（优先 dnf COPR，失败时回退到 GitHub Releases）
if $INSTALL_ZELLIJ; then
    if command -v zellij &>/dev/null; then
        success "zellij 已安装: $(zellij --version)"
    else
        info "安装 zellij..."
        if $DRY_RUN; then
            echo -e "${YELLOW}[DRY-RUN]${NC} dnf install -y zellij (或从 GitHub Releases 下载)"
        else
            if ! $SUDO dnf install -y zellij 2>/dev/null; then
                ARCH="$(uname -m)"
                TMP_ZELLIJ="$(mktemp -d)"
                curl -fsSL "https://github.com/zellij-org/zellij/releases/latest/download/zellij-${ARCH}-unknown-linux-musl.tar.gz" \
                    | tar -xz -C "$TMP_ZELLIJ"
                $SUDO install -m 0755 "$TMP_ZELLIJ/zellij" /usr/local/bin/zellij
                rm -rf "$TMP_ZELLIJ"
            fi
            success "zellij 安装完成"
        fi
    fi
fi

# 6. 部署 Ghostty、Starship 与 Zsh 配置文件
info "部署配置文件..."
run_cmd mkdir -p "$HOME/.config/ghostty"

if [[ -f "$CONFIGS_DIR/ghostty.config" ]]; then
    if [[ -f "$HOME/.config/ghostty/config" ]]; then
        run_cmd cp "$HOME/.config/ghostty/config" "$HOME/.config/ghostty/config.bak.$(date +%s)"
    fi
    run_cmd cp "$CONFIGS_DIR/ghostty.config" "$HOME/.config/ghostty/config"
    success "已部署 ~/.config/ghostty/config"
else
    warn "未找到 $CONFIGS_DIR/ghostty.config，跳过"
fi

if [[ -f "$CONFIGS_DIR/starship.toml" ]]; then
    if [[ -f "$HOME/.config/starship.toml" ]]; then
        run_cmd cp "$HOME/.config/starship.toml" "$HOME/.config/starship.toml.bak.$(date +%s)"
    fi
    run_cmd cp "$CONFIGS_DIR/starship.toml" "$HOME/.config/starship.toml"
    # Fedora 桌面环境启用命令耗时通知
    if ! $DRY_RUN; then
        sed -i 's/^show_notifications = false/show_notifications = true/' "$HOME/.config/starship.toml"
    fi
    success "已部署 ~/.config/starship.toml"
else
    warn "未找到 $CONFIGS_DIR/starship.toml，跳过"
fi

if [[ -f "$CONFIGS_DIR/.zshrc" ]]; then
    if [[ -f "$HOME/.zshrc" ]]; then
        run_cmd cp "$HOME/.zshrc" "$HOME/.zshrc.bak.$(date +%s)"
    fi
    run_cmd cp "$CONFIGS_DIR/.zshrc" "$HOME/.zshrc"
    # Fedora 下若不需要腾讯云 Node 镜像，默认注释掉以走官方源（用户可按需启用）
    if ! $DRY_RUN; then
        sed -i 's|^export FNM_NODE_DIST_MIRROR=.*|# &|' "$HOME/.zshrc"
    fi
    success "已部署 ~/.zshrc"
else
    warn "未找到 $CONFIGS_DIR/.zshrc，跳过"
fi

# 7. 配置 git-delta 全局选项
if command -v delta &>/dev/null || $DRY_RUN; then
    info "配置 git-delta..."
    run_cmd git config --global core.pager delta
    run_cmd git config --global interactive.diffFilter "delta --color-only"
    run_cmd git config --global delta.navigate true
    run_cmd git config --global delta.dark true
    run_cmd git config --global delta.line-numbers true
    run_cmd git config --global delta.side-by-side true
    run_cmd git config --global merge.conflictstyle diff3
    run_cmd git config --global diff.colorMoved default
    success "git-delta 配置完成"
fi

# 8. 切换当前用户默认 Shell 为 zsh
ZSH_BIN="$(command -v zsh || echo /usr/bin/zsh)"
TARGET_USER="${USER:-$(whoami)}"
CURRENT_LOGIN_SHELL="$(getent passwd "$TARGET_USER" | cut -d: -f7 || echo "$SHELL")"
if [[ "$CURRENT_LOGIN_SHELL" != "$ZSH_BIN" ]]; then
    info "将 $TARGET_USER 默认 Shell 切换为 $ZSH_BIN..."
    run_cmd chsh -s "$ZSH_BIN" "$TARGET_USER"
    success "默认 Shell 已切换为 zsh"
else
    success "当前默认 Shell 已是 zsh"
fi

echo ""
success "Fedora（带 GUI）终端环境全部部署完成！请重新打开 Ghostty 体验。"
