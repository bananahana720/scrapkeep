// Ends a tool's start that would use the player's real saves. horde_stepper_init calls it while the engine sets itself
// up: before the engine opens user://logs, and before any script, autoload or --check-only runs. It decides from the
// environment and the command line alone and opens no save folder.
// The rule is the same as in scripts/engine-starter/godot.

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#include <sys/stat.h>
#include <unistd.h>

#ifdef __APPLE__
#include <crt_externs.h>
#endif

namespace {

constexpr int EXIT_REFUSED = 78;

// Switches only tools use. An entry that ends with * stands for everything that begins like it.
constexpr const char *TOOL_SWITCHES[] = {
	"-s", "--script", "--headless", "headless", "Dummy", "--check-only", "--import", "--export-*", "--write-movie",
	"--quit", "--quit-after", "--fixed-fps", "--doctool", "--gdscript-docs", "--build-solutions", "--dump-*",
	"--self-play*", "--dev", "--dev-*", "--agent-play*", "--film-*", "--ace-check", "--boot-profile",
	"--collect-materials", "--hit-log*", "--horde-native*", "--live-early-play", "--pack-pressure*", "--start-drive*",
	"--table*", "--trace-loads", "--tune-unruled", "--yard*", "--begin-stage*", "--view-*",
};

constexpr const char *AGENT_SHELLS[] = {
	"CLAUDECODE", "AI_AGENT", "CODEX_THREAD_ID", "CODEX_SANDBOX", "ANTIGRAVITY_AGENT", "GEMINI_CLI",
};

std::string env(const char *name) {
	const char *value = std::getenv(name);
	return value ? value : "";
}

std::vector<std::string> command_line() {
	std::vector<std::string> args;
#ifdef __APPLE__
	char **argv = *_NSGetArgv();
	for (int i = 1; i < *_NSGetArgc(); i++) {
		args.push_back(argv[i]);
	}
#else
	if (FILE *file = std::fopen("/proc/self/cmdline", "rb")) {
		std::string word;
		for (int c = std::fgetc(file); c != EOF; c = std::fgetc(file)) {
			if (c) {
				word += static_cast<char>(c);
			} else {
				args.push_back(word);
				word.clear();
			}
		}
		std::fclose(file);
		if (!args.empty()) {
			args.erase(args.begin());
		}
	}
#endif
	return args;
}

bool is_tool_switch(const std::string &arg) {
	for (const char *entry : TOOL_SWITCHES) {
		const size_t length = std::strlen(entry);
		if (entry[length - 1] == '*' ? arg.compare(0, length - 1, entry, length - 1) == 0 : arg == entry) {
			return true;
		}
	}
	return false;
}

// Why this start is a tool's, empty for a player's.
std::string tool_start() {
	bool editor = false;
	for (const std::string &arg : command_line()) {
		if (is_tool_switch(arg)) {
			return arg;
		}
		editor = editor || arg == "-e" || arg == "--editor";
	}
	for (const char *name : AGENT_SHELLS) {
		if (!env(name).empty()) {
			return "an agent's shell";
		}
	}
	// The engine stands in the project folder by now. In a linked git worktree .git is a file.
	struct stat info;
	if (!editor && stat("../../.git", &info) == 0 && S_ISREG(info.st_mode)) {
		return "a linked worktree";
	}
	return "";
}

// The path without //, /./ and /../, as text.
std::string tidy(const std::string &path) {
	std::string out;
	for (size_t at = 0; at < path.size();) {
		size_t end = path.find('/', at);
		end = end == std::string::npos ? path.size() : end;
		const std::string part = path.substr(at, end - at);
		if (part == "..") {
			out.erase(out.empty() ? 0 : out.rfind('/'));
		} else if (!part.empty() && part != ".") {
			out += "/" + part;
		}
		at = end + 1;
	}
	return out;
}

bool starts_with(const std::string &text, const std::string &start) {
	return text.compare(0, start.size(), start) == 0;
}

// True for /TOP/<one name>/BELOW...
bool in_a_home(const std::string &path, const std::string &top, const std::string &below) {
	const std::string homes = "/" + top + "/";
	if (!starts_with(path, homes)) {
		return false;
	}
	const size_t slash = path.find('/', homes.size());
	return slash != std::string::npos && path.compare(slash + 1, below.size(), below) == 0;
}

// Where the engine puts user://. It ignores an XDG_DATA_HOME that is empty or not a full path, macOS never reads it.
std::string save_folder() {
#ifdef __APPLE__
	const std::string data = env("HOME") + "/Library/Application Support";
#else
	const std::string named = env("XDG_DATA_HOME");
	const std::string data = starts_with(named, "/") ? named : env("HOME") + "/.local/share";
#endif
	return tidy(data + "/godot/app_userdata/core-loop");
}

bool is_real(std::string saves) {
	const std::string volume = "/System/Volumes/Data";
	if (starts_with(saves, volume + "/")) {
		saves.erase(0, volume.size());
	}
	// For tests: one more folder to be treated as real.
	const std::string also = env("SCRAPKEEP_ALSO_REAL_SAVES");
	return in_a_home(saves, "home", ".local/share/") || in_a_home(saves, "Users", "Library/") ||
			(!also.empty() && starts_with(saves + "/", tidy(also) + "/"));
}

} // namespace

void refuse_tool_start_on_real_saves() {
	const std::string why = tool_start();
	if (why.empty() || !is_real(save_folder())) {
		return;
	}
#ifdef __APPLE__
	const char *set_this = "HOME";
#else
	const char *set_this = "XDG_DATA_HOME";
#endif
	std::fprintf(stderr,
			"Scrapkeep: refused (%s): this start would use the player's real saves. "
			"Set %s to a full path under your checkout's artifacts/local.\n",
			why.c_str(), set_this);
	std::fflush(stderr);
	_exit(EXIT_REFUSED);
}
