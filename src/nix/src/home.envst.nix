{ config, pkgs, ... }:

{
  nixpkgs.config.allowUnfree = true;
  home.username = "${USER}";
  home.homeDirectory = "${HOME}";
  home.stateVersion = "26.05";

  home.packages = with pkgs; [
    btop
    cppcheck
    frp
    highlight
    lesspipe
    ncdu
    openssl
    parquet-tools
    pgcli
    pspg
    qbittorrent-nox
    silver-searcher-ng
    tree-sitter
    transmission_4
    unrar
    xmake
  ];

  # 尽量不要用 home-manager 安装软件库，只用来安装命令行工具，
  # 软件库请使用 nix-shell 或者 nix develop 或者 vcpkg 配置开发环境。
  # 因为 nix 的编译工具链和系统环境里面不一样，会出现 glibc 或者 stdc++ 版本不一致的问题，导致编译失败。

  # 另外 home-manager 不会自动将软件库的 include 目录加入 C++ 头文件搜索路径，
  # 也不会自动将软件库的 lib 目录加入 C++ 链接器搜索路径，
  # home-manager 会把软件库的 include 放在 .nix-profile/include 目录下，
  # 把软件库的 lib 放在 .nix-profile/lib 目录下，
  # 我们需要一些环境变量来告诉 C++ 编译器和链接器去哪里找这些目录，

  # home.sessionVariables = {
  #   # 自动将 home-manager 环境变量中的 include 目录加入 C++ 头文件搜索路径
  #   CPLUS_INCLUDE_PATH = "$HOME/.nix-profile/include:\$CPLUS_INCLUDE_PATH";
  #   CPATH = "$HOME/.nix-profile/include:\$CPATH";
  #   # 自动将 home-manager 环境变量中的 lib 目录加入 C++ 链接器搜索路径
  #   LIBRARY_PATH = "$HOME/.nix-profile/lib:\$LIBRARY_PATH";
  # };

  programs.home-manager.enable = true;
}
