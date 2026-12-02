#!/usr/bin/env bash
#
# setup-debian.sh — Debian 13（trixie）无 GUI 终端环境一键部署脚本
# 基于 lewislulu/terminal-setup 裁剪适配：
#   - 跳过 Ghostty 桌面终端与 build-essential 编译套件
#   - 优先通过 Debian 13 官方 apt 源安装核心 CLI 工具与 Zsh 插件
#   - 安装 fnm + Node.js LTS（使用腾讯云镜像加速）与 Zellij
#   - 部署已适配 Linux 的 Starship（Catppuccin Mocha）与 .zshrc 配置
#
# 用法:
#   ./setup-debian.sh             # 执行完整安装与配置
#   ./setup-debian.sh --dry-run   # 仅预览执行步骤，不做实际修改

set -euo pipefail

DRY_RUN=false
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=true ;;
        *)
            echo "未知参数: $arg" >&2
            echo "用法: $0 [--dry-run]" >&2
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

# 校验运行环境为 Debian/Ubuntu 系
if [[ ! -f /etc/debian_version ]]; then
    error "当前脚本仅适用于 Debian / Ubuntu 系列系统。"
fi

# 兼容 root 与普通用户的提权前缀
SUDO=""
if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    SUDO="sudo"
fi

# 1. 通过 apt 安装 Zsh、插件及核心 CLI 工具
APT_PACKAGES=(
    curl
    git
    unzip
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
    tealdeer
)

info "更新 apt 索引并安装核心组件..."
run_cmd $SUDO apt-get update
run_cmd env DEBIAN_FRONTEND=noninteractive $SUDO apt-get install -y "${APT_PACKAGES[@]}"
success "apt 核心组件安装完成"

# 2. 为 Debian 改名命令创建标准软链接（batcat -> bat, fdfind -> fd）
info "检查并创建 bat / fd 软链接..."
run_cmd mkdir -p "$HOME/.local/bin"
if command -v batcat &>/dev/null; then
    run_cmd ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"
fi
if command -v fdfind &>/dev/null; then
    run_cmd ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
fi
export PATH="$HOME/.local/bin:$PATH"
success "软链接就绪"

# 3. 安装 fnm 与 Node.js LTS（使用腾讯云 Node 镜像加速）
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
    export FNM_NODE_DIST_MIRROR="${FNM_NODE_DIST_MIRROR:-https://mirrors.tencent.com/nodejs-release/}"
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

# 4. 安装 Zellij 终端复用器
if command -v zellij &>/dev/null; then
    success "zellij 已安装: $(zellij --version)"
else
    info "安装 zellij..."
    ARCH="$(uname -m)"
    case "$ARCH" in
        x86_64|aarch64) ;;
        *) error "不支持的架构: $ARCH" ;;
    esac
    if $DRY_RUN; then
        echo -e "${YELLOW}[DRY-RUN]${NC} 下载 zellij-${ARCH}-unknown-linux-musl.tar.gz 并安装到 /usr/local/bin/zellij"
    else
        TMP_ZELLIJ="$(mktemp -d)"
        curl -fsSL "https://github.com/zellij-org/zellij/releases/latest/download/zellij-${ARCH}-unknown-linux-musl.tar.gz" \
            | tar -xz -C "$TMP_ZELLIJ"
        $SUDO install -m 0755 "$TMP_ZELLIJ/zellij" /usr/local/bin/zellij
        rm -rf "$TMP_ZELLIJ"
        success "zellij 安装完成"
    fi
fi

# 5. 若存在 fonts/ 目录则同步 MesloLGS NF 字体到 ~/.local/share/fonts/
if [[ -d "$FONT_SRC_DIR" ]]; then
    info "检测到本地 fonts/ 目录，部署字体到 ~/.local/share/fonts/..."
    run_cmd mkdir -p "$HOME/.local/share/fonts"
    for ttf in "$FONT_SRC_DIR"/*.ttf; do
        [[ -f "$ttf" ]] && run_cmd cp "$ttf" "$HOME/.local/share/fonts/"
    done
    if command -v fc-cache &>/dev/null; then
        run_cmd fc-cache -fv "$HOME/.local/share/fonts"
    fi
    success "字体文件部署完成"
fi

# 6. 备份并部署配置文件
info "部署 Starship 与 Zsh 配置文件..."
run_cmd mkdir -p "$HOME/.config"

if [[ -f "$CONFIGS_DIR/starship.toml" ]]; then
    if [[ -f "$HOME/.config/starship.toml" ]]; then
        run_cmd cp "$HOME/.config/starship.toml" "$HOME/.config/starship.toml.bak.$(date +%s)"
    fi
    run_cmd cp "$CONFIGS_DIR/starship.toml" "$HOME/.config/starship.toml"
    success "已部署 ~/.config/starship.toml"
else
    warn "未找到 $CONFIGS_DIR/starship.toml，跳过"
fi

if [[ -f "$CONFIGS_DIR/.zshrc" ]]; then
    if [[ -f "$HOME/.zshrc" ]]; then
        run_cmd cp "$HOME/.zshrc" "$HOME/.zshrc.bak.$(date +%s)"
    fi
    run_cmd cp "$CONFIGS_DIR/.zshrc" "$HOME/.zshrc"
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

# 8. 切换默认 Shell 为 zsh
ZSH_BIN="$(command -v zsh || echo /usr/bin/zsh)"
CURRENT_LOGIN_SHELL="$(getent passwd "$USER" | cut -d: -f7 || echo "$SHELL")"
if [[ "$CURRENT_LOGIN_SHELL" != "$ZSH_BIN" ]]; then
    info "将 $USER 默认 Shell 切换为 $ZSH_BIN..."
    run_cmd chsh -s "$ZSH_BIN" "$USER"
    success "默认 Shell 已切换为 zsh"
else
    success "当前默认 Shell 已是 zsh"
fi

echo ""
success "全部部署完成！重新登录或执行 exec zsh 即可体验新终端环境。"
