# Values shared by the server fragment (modules/server/open-sunsama.nix), the
# desktop client (modules/home-manager/apps/open-sunsama.nix) and the MCP
# registration (modules/home-manager/ai-tools/mcp-servers.nix). Not a flake
# fragment: the leading underscore keeps import-tree from loading this directory.
{
	# https://github.com/kaijiabo/open-sunsama (renamed from ShadowWalker2014/open-sunsama).
	# Custom non-commercial license (personal use is permitted); one maintainer.
	version = "1.2.10";
	rev = "6d023f5356d995e44ad3d864a77432ef225fb01b"; # tag v1.2.10
	srcHash = "sha256-mt1w8cVUQLXQEo9ve5o3/z2VgkOBsEc1ZhDDlXPuXxM=";

	# Two public hostnames, because upstream serves the SPA and the API from
	# different origins: the web build bakes the API origin into its JavaScript
	# (VITE_API_URL), and the API's OAuth issuer and CORS list name both.
	webHost = "tasks.cqjro.ca";
	apiHost = "tasks-api.cqjro.ca";
	webUrl = "https://tasks.cqjro.ca";
	apiUrl = "https://tasks-api.cqjro.ca";

	# free: glance 8081, homepage 8082, linkwarden 8083, miniflux 8084, reactflux 8085,
	# abt 8086, t3code 8088, ntfy 8089, beszel 8090, paperless 8091, tubehaus 8092;
	# 8093, 8096 and 8097 belong to other threads
	webPort = 8094;
	apiPort = 8095;
}
