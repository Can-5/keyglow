#!/usr/bin/env bash
# KeyGlow — RPM ve DEB kütüphane (kaynak crate) paketleri.
# Kullanım: ./packaging/linux/build.sh [deb|rpm|all]
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
WORK_DIR="${WORK_DIR:-$(mktemp -d "${TMPDIR:-/tmp}/keyglow-build.XXXXXX")}"
KEEP_WORK="${KEEP_WORK:-0}"
RELEASE="${RELEASE:-1}"
VERSION="${VERSION:-$(sed -n 's/^version = "\([^"]*\)"/\1/p' "$ROOT_DIR/Cargo.toml" | head -n1)}"
VERSION="${VERSION:-0.1.0}"
LIBDIR="/usr/share/cargo/registry/keyglow-$VERSION"

log()  { printf '[keyglow] %s\n' "$*"; }
die()  { printf '[keyglow] HATA: %s\n' "$*" >&2; exit 1; }
cleanup() {
    if [ "$KEEP_WORK" = "1" ]; then
        log "Geçici dizin korundu: $WORK_DIR"
    else
        rm -rf "$WORK_DIR"
    fi
}
trap cleanup EXIT

TARGETS="deb rpm"
if [ $# -gt 0 ]; then
    TARGETS=""
    for arg in "$@"; do
        case "$arg" in
            deb) TARGETS="$TARGETS deb" ;;
            rpm) TARGETS="$TARGETS rpm" ;;
            all) TARGETS="deb rpm" ;;
            appimage) die "KeyGlow bir kütüphane crate'i; AppImage üretilemiyor (çalıştırılabilir yok)" ;;
            *) die "bilinmeyen hedef: $arg (deb|rpm|all)" ;;
        esac
    done
fi
want() { case " $TARGETS " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

mkdir -p "$DIST_DIR"
log "sürüm=$VERSION release=$RELEASE hedefler:$TARGETS"
log "çalışma dizini: $WORK_DIR"

STAGE="$WORK_DIR/stage"
mkdir -p "$STAGE"
rsync -a \
    --exclude '.git' --exclude '.github' --exclude 'target' \
    --exclude 'dist' --exclude 'packaging' --exclude '.gitignore' \
    --exclude '**/*.rs.bk' --exclude '.DS_Store' \
    "$ROOT_DIR/" "$STAGE/"

# ------------------------------------------------------------------- deb
if want deb; then
    log "DEB hazırlanıyor..."
    DEB="$WORK_DIR/deb"
    mkdir -p "$DEB/DEBIAN" "$DEB$LIBDIR"
    cp -a "$STAGE/." "$DEB$LIBDIR/"
    SIZE_KB="$(du -sk "$DEB/usr/share/cargo" | awk '{s += $1} END {print s}')"

    cat > "$DEB/DEBIAN/control" <<EOF
Package: keyglow
Version: $VERSION
Section: devel
Priority: optional
Architecture: all
Depends: cargo, rustc
Installed-Size: $SIZE_KB
Maintainer: Can-5 <kygszilkaycan@icloud.com>
Homepage: https://github.com/Can-5/keyglow
Description: Klavye ışığı/animasyonu alan mantığı kütüphanesi (Rust crate)
 Orbit için tuş kimliği ve zamanlamadan WPM/ısı haritası üretir;
 yazılan karakterleri asla görmez. Cargo registry kaynak crate'i olarak kurulur.
EOF
    DEB_OUT="$DIST_DIR/keyglow_${VERSION}_all.deb"
    dpkg-deb --build --root-owner-group "$DEB" "$DEB_OUT" >/dev/null
    log "DEB: $DEB_OUT"
fi

# ------------------------------------------------------------------- rpm
if want rpm; then
    log "RPM hazırlanıyor..."
    RPMBUILD="$WORK_DIR/rpmbuild"
    mkdir -p "$RPMBUILD/SPECS" "$RPMBUILD/SOURCES" "$RPMBUILD/BUILD" \
             "$RPMBUILD/RPMS" "$RPMBUILD/SRPMS"
    tar -czf "$RPMBUILD/SOURCES/keyglow-$VERSION.tar.gz" -C "$STAGE" .

    cat > "$RPMBUILD/SPECS/keyglow.spec" <<EOF
%define debug_package %{nil}

Name:           keyglow
Version:        $VERSION
Release:        $RELEASE%{?dist}
Summary:        Klavye ışığı/animasyonu alan mantığı kütüphanesi (Rust crate)
License:        MIT
URL:            https://github.com/Can-5/keyglow
Source0:        keyglow-%{version}.tar.gz
BuildArch:      noarch
Requires:       cargo
Requires:       rustc

%description
Orbit için tuş kimliği ve zamanlamadan WPM/ısı haritası üretir;
yazılan karakterleri asla görmez. Cargo registry kaynak crate'i olarak kurulur.

%prep
%setup -q -c -n keyglow

%build
# Saf Rust kütüphanesi; paket kaynak crate olarak dağıtılır.

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}%{_datadir}/cargo/registry/keyglow-%{version}
cp -a . %{buildroot}%{_datadir}/cargo/registry/keyglow-%{version}/

%files
%license %{_datadir}/cargo/registry/keyglow-%{version}/LICENSE
%doc %{_datadir}/cargo/registry/keyglow-%{version}/README.md
%{_datadir}/cargo/registry/keyglow-%{version}

%changelog
* Thu Dec 03 2026 Can-5 <kygszilkaycan@icloud.com> - $VERSION-$RELEASE
- RPM/DEB kaynak crate paketleri.
EOF

    rpmbuild --define "_topdir $RPMBUILD" -ba "$RPMBUILD/SPECS/keyglow.spec" >/dev/null 2>&1
    RPM_OUT="$(find "$RPMBUILD/RPMS" -name '*.rpm' -type f | head -n1)"
    [ -n "$RPM_OUT" ] || die "RPM üretilemedi"
    cp "$RPM_OUT" "$DIST_DIR/$(basename "$RPM_OUT")"
    log "RPM: $DIST_DIR/$(basename "$RPM_OUT")"
fi

log "tamamlandı. Çıktılar:"
ls -lh "$DIST_DIR" | sed 's/^/    /'
