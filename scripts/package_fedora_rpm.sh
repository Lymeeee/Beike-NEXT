#!/usr/bin/env bash
set -euxo pipefail

APP_VERSION="${1:?Usage: package_fedora_rpm.sh <version>}"

dnf install -y rpm-build
mkdir -p /root/rpmbuild/{BUILD,RPMS,SOURCES,SPECS,SRPMS}

cat > /root/rpmbuild/SPECS/beike-next.spec <<'EOF'
Name:           beike-next
Version:        %{app_version}
Release:        1%{?dist}
Summary:        The Integrated Campus Assistant for USTB
License:        GPL-3.0-or-later
URL:            https://github.com/lymeeee/Beike-NEXT
AutoReqProv:    no
Requires:       gtk3, gstreamer1, gstreamer1-plugins-base, xz-libs

%define _build_id_links none
%global __brp_check_rpaths %{nil}

%description
Beike-NEXT — The Integrated Campus Assistant for USTB.

%install
mkdir -p %{buildroot}/opt/beike-next
cp -a /work/build/linux/arm64/release/bundle/. %{buildroot}/opt/beike-next/
mkdir -p %{buildroot}/usr/bin
ln -s /opt/beike-next/beike_next %{buildroot}/usr/bin/beike_next
mkdir -p %{buildroot}/usr/share/icons/hicolor/256x256/apps
cp /work/assets/icons/app_icon.png %{buildroot}/usr/share/icons/hicolor/256x256/apps/beike_next.png
mkdir -p %{buildroot}/usr/share/applications
cat > %{buildroot}/usr/share/applications/beike_next.desktop <<'DESKTOP'
[Desktop Entry]
Name=Beike NEXT
Comment=The Integrated Campus Assistant for USTB
Exec=/usr/bin/beike_next
Icon=beike_next
Type=Application
Categories=Education;Utility;
Terminal=false
DESKTOP
mkdir -p %{buildroot}/usr/share/gnome-shell/extensions
cp -a /work/linux/gnome-extension/beike-next@lyme.cn %{buildroot}/usr/share/gnome-shell/extensions/

%files
/opt/beike-next
/usr/bin/beike_next
/usr/share/applications/beike_next.desktop
/usr/share/icons/hicolor/256x256/apps/beike_next.png
/usr/share/gnome-shell/extensions/beike-next@lyme.cn
EOF

QA_RPATHS=$(( 0x0001 | 0x0002 | 0x0010 )) rpmbuild -bb --target aarch64 --define "app_version ${APP_VERSION}" /root/rpmbuild/SPECS/beike-next.spec
mkdir -p /work/rpm-out
cp /root/rpmbuild/RPMS/aarch64/beike-next-*.rpm "/work/rpm-out/BeikeNEXT_v${APP_VERSION}_fedora_aarch64.rpm"
