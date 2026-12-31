# Open Sunsama desktop app (Tauri 2), built from source against the self-hosted API.
#
# The edits in postPatch are a deliberate, permanent divergence for self-hosting,
# not workarounds awaiting an upstream fix (so no upstream-registry row): upstream
# hard-codes api.opensunsama.com in the HTTP capability and the updater, and signs
# its own update artifacts. The libappindicator path substitution is the usual
# nixpkgs treatment of Tauri apps (cc-switch does the same): the crate dlopens
# the library by soname, which autoPatchelf cannot see.
# The no-title-bar and no-menu-bar edits are look preferences, not workarounds.
{
	lib,
	rustPlatform,
	cargo-tauri,
	jq,
	moreutils,
	pkg-config,
	wrapGAppsHook3,
	glib-networking,
	libayatana-appindicator,
	libsoup_3,
	openssl,
	webkitgtk_4_1,
	gtk3,
	# from package.nix
	version,
	src,
	web,
	apiUrl,
}:
let
	apiHost = lib.removePrefix "https://" apiUrl;
in
rustPlatform.buildRustPackage {
	pname = "open-sunsama-desktop";
	inherit version src;

	cargoRoot = "apps/desktop/src-tauri";
	buildAndTestSubdir = "apps/desktop/src-tauri";
	cargoHash = "sha256-S5DN5y7OraBSiNTGKuWggjEnJB2bbm+vgdK9Uexzscg=";

	postPatch = ''
		conf=apps/desktop/src-tauri/tauri.conf.json
		# The frontend is the web build below (so `bun`/`node` are not needed here),
		# no updater artifacts (they need upstream's signing key), and the updater
		# asks the self-hosted API instead of opensunsama.com: it answers 204 "no
		# update" until releases are published there.
		# No title bar: GTK3 on Wayland always draws its own and cannot be told not to
		# from outside (running the app through XWayland dropped it but rendered a
		# blank page on THEOCIDE's NVIDIA), so the window is created without
		# decorations; the compositor moves and resizes it.
		jq --arg endpoint "${apiUrl}/releases/update/{{target}}/{{current_version}}" '
			del(.build.beforeBuildCommand) |
			.bundle.createUpdaterArtifacts = false |
			.app.windows |= map(.decorations = false) |
			.plugins.updater.endpoints = [$endpoint]
		' $conf | sponge $conf
		grep -q '"decorations": false' $conf

		# No native menu bar: it is a GTK menu (Stylix themes it, so it does not match
		# the web view) that the web app does not have. The tray icon carries the
		# update and recovery items; the global shortcuts are registered separately.
		substituteInPlace apps/desktop/src-tauri/src/lib.rs \
			--replace-fail "menu::create_menu(app)?;" "let _ = menu::create_menu;"

		# Tauri's HTTP plugin only lets the app call hosts named in its capability;
		# the web build calls the API through it.
		caps=apps/desktop/src-tauri/capabilities/default.json
		substituteInPlace $caps \
			--replace-fail "https://api.opensunsama.com/**" "${apiUrl}/**" \
			--replace-fail "wss://api.opensunsama.com/**" "wss://${apiHost}/**"

		# libappindicator-sys dlopens libayatana-appindicator3.so.1 at runtime;
		# autoPatchelf cannot see that, so name the store path.
		substituteInPlace $cargoDepsCopy/*/libappindicator-sys-*/src/lib.rs \
			--replace-fail "libayatana-appindicator3.so.1" "${libayatana-appindicator}/lib/libayatana-appindicator3.so.1"
	'';

	# tauri-build embeds frontendDist (../dist) at compile time.
	preBuild = ''
		cp -r ${web} apps/desktop/dist
		chmod -R u+w apps/desktop/dist
	'';

	nativeBuildInputs = [
		cargo-tauri.hook
		jq
		moreutils
		pkg-config
		wrapGAppsHook3
	];

	buildInputs = [
		glib-networking
		gtk3
		libayatana-appindicator
		libsoup_3
		openssl
		webkitgtk_4_1
	];

	# the JS packages are not installed here, so `cargo tauri build` cannot compare
	# their versions with the crates'
	tauriBuildFlags = [ "--ignore-version-mismatches" ];

	doCheck = false;

	meta = {
		description = "Open Sunsama desktop app, pointed at a self-hosted server";
		homepage = "https://github.com/kaijiabo/open-sunsama";
		mainProgram = "open-sunsama-desktop";
		platforms = [ "x86_64-linux" ];
	};
}
