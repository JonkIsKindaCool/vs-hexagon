import vscode.*;
import js.node.Fs;
import js.node.Path;
import js.node.ChildProcess;
import haxe.Json;

class Main {
	static var watcher:FileSystemWatcher;
	static var statusBar:StatusBarItem;
	static var currentTarget:String = "interp";

	@:expose("activate")
	static function activate(ctx:ExtensionContext) {
		statusBar = Vscode.window.createStatusBarItem(StatusBarAlignment.Left, 100);
		statusBar.command = "hexagon.selectTarget";
		ctx.subscriptions.push(statusBar);

		ctx.subscriptions.push(Vscode.commands.registerCommand("hexagon.selectTarget", selectTarget));
		ctx.subscriptions.push(Vscode.commands.registerCommand("hexagon.buildProject", buildProject));
		ctx.subscriptions.push(Vscode.commands.registerCommand("hexagon.testProject", testProject));
		
		watcher = Vscode.workspace.createFileSystemWatcher("**/hexagon.json");
		watcher.onDidChange(_ -> refresh());
		watcher.onDidCreate(_ -> refresh());
		ctx.subscriptions.push(watcher);

		var config = Vscode.workspace.getConfiguration("hexagon");
		currentTarget = config.get("selectedTarget", "interp");
		
		updateStatusBar();
		refresh();
	}

	static function selectTarget() {
		var targets = [
			{label: "interp", description: "Interpreter (for LSP)"},
			{label: "hl", description: "HashLink VM"},
			{label: "js", description: "JavaScript"},
			{label: "cpp", description: "C++"},
			{label: "linux", description: "Linux (C++)"},
			{label: "mac", description: "macOS (C++)"},
			{label: "windows", description: "Windows (C++)"},
			{label: "cs", description: "C#"},
			{label: "jvm", description: "Java VM"},
			{label: "python", description: "Python"},
			{label: "lua", description: "Lua"},
			{label: "neko", description: "Neko VM"}
		];

		Vscode.window.showQuickPick(targets, {placeHolder: "Select build target for LSP"}).then(selected -> {
			if (selected != null) {
				currentTarget = selected.label;
				Vscode.workspace.getConfiguration("hexagon").update("selectedTarget", currentTarget, ConfigurationTarget.Workspace);
				updateStatusBar();
				refresh();
			}
		});
	}

	static function updateStatusBar() {
		statusBar.text = '$(target) Hexagon: ${currentTarget}';
		statusBar.tooltip = 'Click to change target';
		statusBar.show();
	}

	static function buildProject() {
		var terminal = Vscode.window.createTerminal("Hexagon Build");
		terminal.show();
		terminal.sendText('haxelib --global run hexagon build ${currentTarget}');
	}

	static function testProject() {
		var terminal = Vscode.window.createTerminal("Hexagon Test");
		terminal.show();
		terminal.sendText('haxelib --global run hexagon test ${currentTarget}');
		terminal.dispose();
	}

	static function refresh() {
		var folders = Vscode.workspace.workspaceFolders;
		if (folders == null || folders.length == 0) return;

		var root = folders[0].uri.fsPath;
		var buildJson = Path.join(root, "hexagon.json");

		if (!Fs.existsSync(buildJson)) return;

		ChildProcess.exec('haxelib --global run hexagon display ${currentTarget}', {cwd: root}, (err, stdout, stderr) -> {
			if (err != null) {
				Vscode.window.showErrorMessage('Hexagon error: ${err.message}');
				return;
			}

			var content = Fs.readFileSync(buildJson, "utf8");
			var data:Dynamic = Json.parse(content);
			var exportPath = data.paths.export;
			var hxmlPath = '${exportPath}/helper/build_${currentTarget}.hxml';

			updateSettings(root, hxmlPath);
			Vscode.window.showInformationMessage('Hexagon: LSP configured for ${currentTarget}');
		});
	}

	static function updateSettings(root:String, hxmlPath:String) {
		var vscodeDir = Path.join(root, ".vscode");
		var settingsPath = Path.join(vscodeDir, "settings.json");

		if (!Fs.existsSync(vscodeDir)) Fs.mkdirSync(vscodeDir);

		var settings:Dynamic = {};
		if (Fs.existsSync(settingsPath)) {
			try {
				settings = Json.parse(Fs.readFileSync(settingsPath, "utf8"));
			} catch (e:Dynamic) {
				settings = {};
			}
		}

		Reflect.setField(settings, "haxe.displayConfigurations", [[hxmlPath]]);
		Fs.writeFileSync(settingsPath, Json.stringify(settings, null, "\t"), "utf8");
	}

	@:expose("deactivate")
	static function deactivate() {}
}
