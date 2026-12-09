{ ... }:
{
	# TubeHaus desktop app (Linux build of https://github.com/biolend83/tubehaus):
	# a Compose Desktop app with its own Java runtime and a libmpv player that
	# talks to YouTube directly. It is optional-synced with the self-hosted
	# server in modules/server/tubehaus.nix: Settings -> "TubeHaus server",
	# address https://tube.cqjro.ca, the account name and password. Turn OFF
	# "Play videos through the server" there: the tunnel only carries library
	# sync, so video has to come straight from YouTube (README, "TubeHaus").
	#
	# Not in nixpkgs. The upstream .deb is unpacked (layout per upstream's AUR
	# package: /opt/tubehaus/bin/TubeHaus) and run inside an FHS environment,
	# which gives the bundled JVM and the system libmpv the standard library
	# paths they expect. Bump `version` (the app's `app-v*` release tag, not
	# the server's `v*`) and the hash together.
	flake.modules.homeManager."tubehaus-app" = { pkgs, ... }:
		let
			version = "2.7.0";
			deb = pkgs.fetchurl {
				url = "https://github.com/biolend83/tubehaus/releases/download/app-v${version}/TubeHaus-${version}-linux-amd64.deb";
				hash = "sha256-ayOGKzvtTX4JNxUGxL9WCqlX5xkkIRqwqmmtjxf/wdw=";
			};
			unpacked = pkgs.runCommand "tubehaus-${version}-unpacked" { nativeBuildInputs = [ pkgs.dpkg ]; } ''
				dpkg-deb -x ${deb} $out
			'';
			desktopItem = pkgs.makeDesktopItem {
				name = "tubehaus";
				desktopName = "TubeHaus";
				genericName = "YouTube client";
				comment = "Private YouTube client: no Google account, no ads, no tracking";
				exec = "tubehaus %u";
				icon = "${unpacked}/opt/tubehaus/lib/TubeHaus.png";
				categories = [ "AudioVideo" "Video" "Player" ];
				mimeTypes = [ "x-scheme-handler/tubehaus" ];
			};
			tubehaus = pkgs.buildFHSEnv {
				pname = "tubehaus";
				inherit version;
				targetPkgs = p: with p; [
					mpv-unwrapped # libmpv.so.2: the player (else the app downloads its own copy)
					alsa-lib
					fontconfig
					freetype
					libglvnd
					libpulseaudio
					pipewire
					libxkbcommon
					libx11
					libxcb
					libxext
					libxi
					libxrender
					libxtst
					libxrandr
					libxcursor
					libxxf86vm
					zlib
					glib
					xdg-utils # opens links in the default browser
				];
				# Under Hyprland (XWayland) the Java window keeps its first size and
				# draws in a corner of the tiled window, surrounded by black, because
				# AWT assumes a reparenting window manager. This is the standard fix
				# for Java GUIs on tiling compositors. Known limit: XWayland draws at
				# 1x and Hyprland stretches it, so on THEOCIDE's 1.5x BenQ the app is
				# a little blurry; the 1.0x OLED is sharp. Not fixable from here: the
				# app is Compose/Skiko on AWT, which has no native Wayland backend.
				profile = ''
					export _JAVA_AWT_WM_NONREPARENTING=1
				'';
				runScript = "${unpacked}/opt/tubehaus/bin/TubeHaus";
				extraInstallCommands = ''
					install -m 444 -D ${desktopItem}/share/applications/tubehaus.desktop \
						$out/share/applications/tubehaus.desktop
				'';
				meta = {
					description = "Private YouTube client (desktop app) that syncs with a self-hosted TubeHaus server";
					homepage = "https://github.com/biolend83/tubehaus";
					license = pkgs.lib.licenses.gpl3Only;
					platforms = [ "x86_64-linux" ];
					mainProgram = "tubehaus";
				};
			};
		in {
			home.packages = [ tubehaus ];
		};
}
