"use strict";

/*
	Strict type check of src/ with luau-lsp, real Roblox API types and a Rojo sourcemap.
	Needs `rojo` and `luau-lsp` (rokit install) and Packages/ (wally install).
*/

const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const ROOT = path.join(__dirname, "..");
const TYPES = path.join(ROOT, ".cache", "globalTypes.d.luau");
const TYPES_URL = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau";

function run(command, args) {
	const result = spawnSync(command, args, { cwd: ROOT, encoding: "utf8" });

	if (result.error) {
		throw new Error(`${command}: ${result.error.message}`);
	}

	return result;
}

async function main() {
	if (!fs.existsSync(path.join(ROOT, "Packages"))) {
		throw new Error("Packages/ is missing (run `wally install`)");
	}

	if (!fs.existsSync(TYPES)) {
		const response = await fetch(TYPES_URL);

		if (!response.ok) {
			throw new Error(`could not download Roblox types: ${response.status}`);
		}

		fs.mkdirSync(path.dirname(TYPES), { recursive: true });
		fs.writeFileSync(TYPES, await response.text());
	}

	const map = run("rojo", ["sourcemap", "default.project.json", "-o", "sourcemap.json"]);

	if (map.status !== 0) {
		throw new Error(map.stderr);
	}

	const result = run("luau-lsp", [
		"analyze",
		`--definitions=${TYPES}`,
		"--sourcemap=sourcemap.json",
		"--ignore=Packages/**",
		"src",
	]);

	process.stdout.write(result.stdout + result.stderr);
	process.exitCode = result.status ?? 1;
}

main().catch((error) => {
	console.error(error.message);
	process.exitCode = 1;
});
