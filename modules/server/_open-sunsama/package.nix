# Open Sunsama, built from source: the API (Node bundle), the web app (static
# files) and the stdio MCP server. Not in nixpkgs and upstream publishes no
# image, so everything is built here (nothing is built on MENTICIDE: a MENTICIDE
# closure is built on THEOCIDE).
#
# Dependencies come from one fixed-output derivation holding bun's package
# cache for the whole lockfile (the pattern nixpkgs' opencode uses); each build
# then runs `bun install --offline` for just the workspaces it needs. A new
# `bunDepsHash` is needed whenever `rev` or upstream's bun.lock changes.
{
	lib,
	callPackage,
	stdenv,
	fetchFromGitHub,
	applyPatches,
	bun,
	nodejs_24,
	zstd,
	writableTmpDirAsHomeHook,
	makeBinaryWrapper,
	# https://tasks-api.example: baked into the web app's JavaScript at build time
	apiUrl ? (import ./config.nix).apiUrl,
}:
let
	cfg = import ./config.nix;
	inherit (cfg) version;
	nodejs = nodejs_24; # upstream's Dockerfile runs node:24

	src = fetchFromGitHub {
		owner = "kaijiabo";
		repo = "open-sunsama";
		inherit (cfg) rev;
		hash = cfg.srcHash;
	};

	# Upstream plus two small patches (both are opt-in through an environment
	# variable and change nothing when it is unset):
	#   single-user.patch  SINGLE_USER=true closes /auth/register once one account exists
	#   listen-host.patch  LISTEN_HOST=127.0.0.1 binds the API to loopback (it listens on
	#                      every interface otherwise)
	patchedSrc = applyPatches {
		name = "open-sunsama-src-${version}";
		inherit src;
		patches = [ ./single-user.patch ./listen-host.patch ];
	};

	bunDeps = stdenv.mkDerivation {
		pname = "open-sunsama-bun-deps";
		inherit version src;
		nativeBuildInputs = [ bun writableTmpDirAsHomeHook zstd ];
		dontConfigure = true;
		impureEnvVars = lib.fetchers.proxyImpureEnvVars;
		buildPhase = ''
			runHook preBuild
			export BUN_INSTALL_CACHE_DIR=$(mktemp -d)/bun-cache
			# every platform's optional packages (sharp, esbuild, ...), so the hash
			# does not depend on the machine that fetches
			bun pm fetch --os='*' --cpu='*' --libc='*'
			find "$BUN_INSTALL_CACHE_DIR" -mindepth 2 -maxdepth 3 -type l -delete
			find "$BUN_INSTALL_CACHE_DIR" -mindepth 1 -maxdepth 2 -type d -empty -delete
			mkdir -p $out
			LC_ALL=C tar \
				--sort=name \
				--mtime="@$SOURCE_DATE_EPOCH" \
				--owner=0 --group=0 --numeric-owner \
				--pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime \
				--zstd -cf $out/bun-cache.tar.zst \
				-C "$BUN_INSTALL_CACHE_DIR" .
			runHook postBuild
		'';
		dontInstall = true;
		outputHash = "sha256-jYgfD/kyLFFXuQ/AhkGXHJejdN67lUzji9X9RvJPDq0=";
		outputHashMode = "recursive";
	};

	# `bun install --offline` of the given workspaces from the fetched cache.
	installDeps = { workspaces, production ? false }: ''
		export BUN_INSTALL_CACHE_DIR="$(mktemp -d)"
		tar --zstd --no-same-owner -xf ${bunDeps}/bun-cache.tar.zst -C "$BUN_INSTALL_CACHE_DIR"
		bun install ${lib.concatMapStringsSep " " (w: "--filter '${w}'") workspaces} \
			--offline --frozen-lockfile --ignore-scripts --linker=hoisted ${lib.optionalString production "--production"}
		patchShebangs node_modules
	'';

	common = {
		inherit version src;
		strictDeps = true;
	};

	# The web build ships blog hero images of ~570 MB; the app does not use them
	# (upstream's desktop build drops the same paths in prepare-frontend.mjs).
	pruneMarketing = ''
		find $out -maxdepth 1 \( -name 'blog-*' -o -name landing -o -name og-image.png \) -exec rm -rf {} +
	'';
in
lib.fix (self: {
	inherit bunDeps patchedSrc;

	# `$out/bin/open-sunsama-api` runs the bundle; migrations are applied from
	# $out/lib/open-sunsama/drizzle (point MIGRATIONS_DIR at it).
	api = stdenv.mkDerivation (common // {
		pname = "open-sunsama-api";
		src = patchedSrc; # the only package that needs the patches
		nativeBuildInputs = [ bun nodejs writableTmpDirAsHomeHook zstd makeBinaryWrapper ];
		configurePhase = ''
			runHook preConfigure
			${installDeps { workspaces = [ "./apps/api" "./packages/database" "./packages/types" "./packages/utils" "./mcp" ]; }}
			runHook postConfigure
		'';
		buildPhase = ''
			runHook preBuild
			(cd apps/api && bun run build)
			runHook postBuild
		'';
		installPhase = ''
			runHook preInstall
			dest=$out/lib/open-sunsama
			mkdir -p $dest
			cp -r apps/api/dist $dest/dist
			cp apps/api/package.json $dest/package.json # "type": "module"
			cp -r packages/database/drizzle $dest/drizzle

			# production dependencies only; workspace packages are bundled into dist
			rm -rf node_modules
			${installDeps { workspaces = [ "./apps/api" ]; production = true; }}
			rm -rf node_modules/@open-sunsama
			# musl builds of the native addons are never loaded here
			find node_modules \( -name '*musl*' -o -name '*linuxmusl*' \) -prune -exec rm -rf {} +
			cp -r node_modules $dest/node_modules

			# sharp's libvips and bcrypt's addon are prebuilt and need libstdc++. They
			# are found through LD_LIBRARY_PATH, not patched with autoPatchelfHook:
			# patchelf corrupts libvips-cpp.so (it segfaults while loading).
			makeBinaryWrapper ${nodejs}/bin/node $out/bin/open-sunsama-api \
				--add-flags $dest/dist/index.js \
				--prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ stdenv.cc.cc.lib ]}
			runHook postInstall
		'';
		meta.mainProgram = "open-sunsama-api";
	});

	# Static files for nginx; VITE_API_URL is baked in (see `apiUrl`).
	web = stdenv.mkDerivation (common // {
		pname = "open-sunsama-web";
		nativeBuildInputs = [ bun nodejs writableTmpDirAsHomeHook zstd ];
		env = {
			VITE_API_URL = apiUrl;
			NODE_OPTIONS = "--max-old-space-size=6144";
		};
		configurePhase = ''
			runHook preConfigure
			${installDeps { workspaces = [ "./apps/web" "./packages/types" "./packages/utils" "./packages/api-client" ]; }}
			runHook postConfigure
		'';
		# `vite build` only: upstream's `build` script also pre-renders the marketing
		# site and runs SEO checks against its own URLs, none of which the app needs.
		buildPhase = ''
			runHook preBuild
			(cd apps/web && bun run vite build)
			runHook postBuild
		'';
		installPhase = ''
			runHook preInstall
			cp -r apps/web/dist $out
			chmod -R u+w $out
			${pruneMarketing}
			runHook postInstall
		'';
	});

	# `open-sunsama-mcp` (stdio): OPENSUNSAMA_API_KEY and OPENSUNSAMA_API_URL in the environment.
	mcp = stdenv.mkDerivation (common // {
		pname = "open-sunsama-mcp";
		nativeBuildInputs = [ bun nodejs writableTmpDirAsHomeHook zstd makeBinaryWrapper ];
		configurePhase = ''
			runHook preConfigure
			${installDeps { workspaces = [ "./mcp" ]; }}
			runHook postConfigure
		'';
		buildPhase = ''
			runHook preBuild
			bun build mcp/src/index.ts --target=node --outfile=mcp.js
			runHook postBuild
		'';
		installPhase = ''
			runHook preInstall
			install -Dm644 mcp.js $out/lib/open-sunsama-mcp/index.js
			makeWrapper ${nodejs}/bin/node $out/bin/open-sunsama-mcp --add-flags $out/lib/open-sunsama-mcp/index.js
			runHook postInstall
		'';
		meta.mainProgram = "open-sunsama-mcp";
	});

	# The Tauri desktop app: the same web build inside a WebKitGTK window, with the
	# API address in its HTTP capability and updater endpoint (see desktop.nix).
	desktop = callPackage ./desktop.nix {
		inherit version src apiUrl;
		inherit (self) web;
	};
})
