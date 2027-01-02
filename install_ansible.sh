pkg_installer=${1}
working_dir=${2}

echo pkg_installer=${pkg_installer}

set -ex

alpine_deps() {
  # musl-dev: https://github.com/ocaml/opam-repository/issues/13718
    # py3-pip
  apk upgrade --no-interactive --no-cache
  apk add  --no-interactive --no-cache \
    bash \
    gcc \
    libffi-dev \
    musl-dev \
    rsync \
    git
}

arch_deps() {
  pacman -Syu --noconfirm
  pacman -S --noconfirm \
    base-devel \
    wget \
    rsync \
    git \
    unzip
}

debian_deps() {
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get upgrade --with-new-pkgs -y
  apt-get install -y \
    build-essential \
    wget \
    rsync \
    git
}

${pkg_installer}_deps

# https://docs.astral.sh/uv/reference/environment/
export UV_PYTHON_INSTALL_DIR=/opt/python
export UV_PYTHON_PREFERENCE=only-managed
export UV_PROJECT_ENVIRONMENT=/ansible_env
export UV_NO_CACHE=1

uv_version=0.14.0
uv_dir=$(mktemp -d)
wget -qO- https://github.com/astral-sh/uv/releases/download/${uv_version}/uv-$(uname -m)-unknown-linux-musl.tar.gz | tar -xz -C ${uv_dir} --strip-components=1

# python version: .python-version, ansible + ansible core: pyproject.toml + uv.lock
cd ${working_dir}
${uv_dir}/uv sync --frozen
rm -rf ${uv_dir}
. /ansible_env/bin/activate
python3 --version

# smoketest
bash -lc "/ansible_env/bin/ansible localhost -m ping -c local"
bash -lc "which git"

# run playbook
cd ${working_dir}
ansible-galaxy install -r requirements.yml
ansible-playbook playbook.yml

# Ship no apt package index: a baked one names exact .deb versions that Debian
# prunes from the pool, so downstream installs 404 until this image is rebuilt.
# This must run after the playbook: ansible's apt module runs `apt-get update`
# to install python3-apt, which brings the index back. No-op on alpine and arch.
# Remove the directory, not only its contents: ansible's apt module (core 2.21+)
# runs `apt-get update` when the directory is missing, but takes an empty one as
# a valid index. Consumers that call apt-get directly must update first.
rm -rf /var/lib/apt/lists

rm -rf ${working_dir}
