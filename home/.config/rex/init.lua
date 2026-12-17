-- Keep Pi's keystrokes unbound unless the Rex prefix (Ctrl+;) is pressed.
local prefix = "ctrl+;>"

rex.bind(prefix .. "ctrl+;", "pane.send_key", { key = "ctrl+;" })

rex.bind(prefix .. "c", "client.tab.new")
rex.bind(prefix .. "n", "client.tab.next")
rex.bind(prefix .. "p", "client.tab.previous")
rex.bind(prefix .. "v", "pane.split", { direction = "right" })
rex.bind(prefix .. "s", "pane.split", { direction = "down" })
rex.bind(prefix .. "left", "pane.focus", { direction = "left" })
rex.bind(prefix .. "down", "pane.focus", { direction = "down" })
rex.bind(prefix .. "up", "pane.focus", { direction = "up" })
rex.bind(prefix .. "right", "pane.focus", { direction = "right" })
rex.bind(prefix .. "z", "pane.zoom")
rex.bind(prefix .. "r", "client.config.reload")

-- Pane resize mode keeps adjustment keys out of Pi until Escape.
rex.mode("pane-resize", { exclusive = true })
rex.bind(prefix .. "shift+r", "client.mode.enter", { name = "pane-resize" })
for _, direction in ipairs({ "left", "down", "up", "right" }) do
	rex.bind("pane-resize/" .. direction, "pane.resize", { direction = direction })
end
rex.bind("pane-resize/=", "pane.balance")
rex.bind("pane-resize/escape", "client.mode.exit")

-- Pi reports its resume command (OSC 7577), but this Rex has no built-in pi rule
-- (`rex config check` lists only claude, codex, opencode), so restores skipped it.
rex.set("resume.trust.pi", { command = { "pi", "--session", rex.match.uuid } })
