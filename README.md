# terminal-setup（Debian 无 GUI / Fedora 带 GUI 适配版）

本仓库保存针对 **Debian 13（无 GUI 服务端）** 与 **Fedora Workstation（带 GUI 桌面端）** 裁剪适配后的终端美化与效率工具栈配置（参考自 `lewislulu/terminal-setup`）。

## 目录结构

```text
.
├── README.md
├── setup-debian.sh          # Debian 13 无 GUI 服务端一键部署脚本
├── setup-fedora.sh          # Fedora Workstation（带 GUI）一键部署脚本
├── configs/
│   ├── .zshrc               # Zsh 配置（Starship + 插件 + fzf + zoxide + fnm + 别名）
│   ├── starship.toml        # Catppuccin Mocha 提示符配置
│   └── ghostty.config       # Ghostty 桌面终端配置（Catppuccin Mocha + MesloLGS NF）
└── fonts/                   # MesloLGS NF 字体（Regular / Bold / Italic / Bold Italic）
```

## 1. Debian 13（无 GUI 服务端）

- **适用场景**：云主机 / VPS 纯 SSH 终端，跳过 Ghostty 桌面应用与 `build-essential`。
- **特点**：核心工具全部通过 Debian 13 官方 `apt` 源安装，自动创建 `batcat -> bat`、`fdfind -> fd` 软链接，并配置国内 Node 下载镜像。

```bash
./setup-debian.sh --dry-run   # 预览步骤
./setup-debian.sh             # 实际安装与部署
```

## 2. Fedora Workstation（带 GUI 桌面端）

- **适用场景**：Fedora 桌面环境，完整包含 **Ghostty** 终端、**MesloLGS NF** 字体安装（`fc-cache`）及全部 CLI 工具栈。
- **安装来源**：
  - 官方仓库：`zsh`、`zsh-autosuggestions`、`zsh-syntax-highlighting`、`eza`、`bat`、`fd-find`、`ripgrep`、`fzf`、`btop`、`zoxide`、`jq`、`git-delta`、`lazygit`、`tealdeer`
  - COPR 仓库：`scottames/ghostty`（Ghostty）、`atim/starship`（Starship）、`varlad/zellij`（Zellij，失败时自动回退 GitHub Releases）
  - 字体：`fonts/*.ttf` 自动部署到 `~/.local/share/fonts/` 并刷新字体缓存

```bash
./setup-fedora.sh --dry-run   # 预览步骤
./setup-fedora.sh             # 实际安装与部署（支持 --skip-fnm / --skip-zellij）
```

> 若使用 Fedora Atomic 不可变桌面（如 Silverblue / Kinoite），请按 Ghostty 官方文档添加 `scottames/ghostty` repo 后使用 `rpm-ostree install` 分层安装。
