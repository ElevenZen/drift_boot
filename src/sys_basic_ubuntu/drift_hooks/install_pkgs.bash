set -e
sudo -E apt update

# big stable packages for building software and libraries
sudo -E apt-get update && apt-get install -y --no-install-recommends \
  build-essential pkg-config cmake ninja-build \
  autoconf automake libtool texinfo bison flex \
  libboost-all-dev libcurl4-openssl-dev libtest-output-perl \
  libncurses-dev libreadline-dev libssl-dev libuv1-dev \
  libpq-dev libmariadb-dev libsqlite3-dev libffi-dev libxml2-dev \
  zlib1g-dev libbz2-dev liblzma-dev libzstd-dev \
  lua5.4 liblua5.4-dev \
  python3 python-is-python3 python3-dev python3-pip python3-venv python3-setuptools python3-pylatexenc \
  fontconfig fonts-liberation fonts-noto-cjk fonts-noto-color-emoji

# small packages for basic system utilities
sudo -E apt-get update && apt-get install -y --no-install-recommends \
  ca-certificates gnupg lsb-release software-properties-common \
  locales tzdata sudo procps file less \
  git curl wget vim tmux htop tree fzf ripgrep jq parallel \
  unzip zip xz-utils zstd \
  iproute2 net-tools iputils-ping dnsutils traceroute \
  openssh-client netcat-openbsd tcpdump proxychains4 lynx \
  gdb strace

# Install Microsoft core fonts (uncomment if needed)
# This needs to accept EULA, so may not be suitable for automated scripts.
# sudo apt install ttf-mscorefonts-installer

sudo -E apt clean
set +e
