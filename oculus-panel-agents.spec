Name:           oculus-panel-agents
Version:        27.0
Release:        %autorelease -b 9
Summary:        Coding agents indicator for the panel
License:        GPL-2.0-or-later AND GPL-3.0-or-later
URL:            https://github.com/oculus-desktop/oculus-panel-agents
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  dbus-daemon
BuildRequires:  meson
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gettext
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gio-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(json-glib-1.0)
BuildRequires:  pkgconfig(granite-7)
BuildRequires:  pkgconfig(gtk4) >= 4.22
BuildRequires:  pkgconfig(wingpanel-9)

Requires:       oculus-agent >= 27.0-4
Requires:       oculus-icons >= 27.0-7

%description
The panel indicator that lists the installed coding agents and how much of
their usage limits is left.

%prep
%autosetup

%build
%meson
%meson_build

%check
%meson_test

%install
%meson_install

%files
%license COPYING
%{_libdir}/wingpanel-9/libagents.so
%{_datadir}/metainfo/*.metainfo.xml

%changelog
%autochangelog
