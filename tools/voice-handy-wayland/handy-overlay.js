#!/usr/bin/env gjs
'use strict';

// Handy XWayland Zero-Focus Multi-Monitor Floating Pill
// GNOME Wayland lacks wlr-layer-shell, so Handy's built-in overlay falls back
// to a regular window and steals focus from active input boxes. This script
// tails handy.log and draws a click-through, accept-focus=false X11 POPUP pill.

imports.gi.versions.Gtk = '3.0';
imports.gi.versions.Gdk = '3.0';

const Gtk = imports.gi.Gtk;
const Gdk = imports.gi.Gdk;
const GLib = imports.gi.GLib;
const GLibUnix = imports.gi.GLibUnix;
const Gio = imports.gi.Gio;
const cairo = imports.cairo;

Gtk.init(null);

const SHORTCUT_LABEL = GLib.getenv('HANDY_OVERLAY_SHORTCUT') || 'Ctrl+Shift+K';
const LOG_FILE = GLib.build_filenamev([
    GLib.get_home_dir(),
    '.local', 'share', 'com.pais.handy', 'logs', 'handy.log',
]);

const CSS = `
window.handy-overlay-win {
    background-color: transparent;
}
.handy-pill {
    border-radius: 22px;
    padding: 8px 18px;
    background-color: rgba(20, 22, 28, 0.92);
    border: 1.5px solid rgba(255, 255, 255, 0.16);
    color: #f8fafc;
    font-size: 14px;
    font-weight: 600;
}
.handy-pill.recording {
    border-color: rgba(255, 77, 79, 0.72);
}
.handy-pill.transcribing {
    border-color: rgba(56, 189, 248, 0.72);
}
.handy-dot {
    font-size: 13px;
    margin-right: 4px;
}
.handy-dot.recording {
    color: #ff4d4f;
}
.handy-dot.recording.dim {
    color: rgba(255, 77, 79, 0.35);
}
.handy-dot.transcribing {
    color: #38bdf8;
}
.handy-hint {
    color: rgba(226, 232, 240, 0.65);
    font-size: 12px;
    font-weight: 400;
    margin-left: 8px;
}
`;

const provider = new Gtk.CssProvider();
provider.load_from_data(CSS);
Gtk.StyleContext.add_provider_for_screen(
    Gdk.Screen.get_default(),
    provider,
    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
);

const BOTTOM_MARGIN = 56;
let currentState = 'idle';
let pulseDim = false;
let pulseTimerId = 0;
let watchdogTimerId = 0;
let pills = [];

function createPillForMonitor(monitor) {
    const win = new Gtk.Window({ type: Gtk.WindowType.POPUP });
    win.get_style_context().add_class('handy-overlay-win');
    win.set_decorated(false);
    win.set_resizable(false);
    win.set_app_paintable(true);
    win.set_accept_focus(false);
    win.set_focus_on_map(false);
    win.set_skip_taskbar_hint(true);
    win.set_skip_pager_hint(true);
    win.set_keep_above(true);
    win.stick();

    const visual = Gdk.Screen.get_default().get_rgba_visual();
    if (visual) {
        win.set_visual(visual);
    }

    win.connect('draw', (_widget, cr) => {
        cr.setOperator(cairo.Operator.CLEAR);
        cr.paint();
        cr.setOperator(cairo.Operator.OVER);
        return false;
    });

    const box = new Gtk.Box({
        orientation: Gtk.Orientation.HORIZONTAL,
        spacing: 6,
    });
    box.get_style_context().add_class('handy-pill');

    const dot = new Gtk.Label({ label: '●' });
    dot.get_style_context().add_class('handy-dot');

    const text = new Gtk.Label({ label: '正在语音输入…' });
    const hint = new Gtk.Label({ label: SHORTCUT_LABEL });
    hint.get_style_context().add_class('handy-hint');

    box.pack_start(dot, false, false, 0);
    box.pack_start(text, false, false, 0);
    box.pack_start(hint, false, false, 0);
    win.add(box);

    const makeClickThrough = () => {
        win.input_shape_combine_region(new cairo.Region());
    };
    win.connect('realize', makeClickThrough);
    win.connect('show', makeClickThrough);

    return { win, box, dot, text, hint, monitor };
}

function positionPill(pill) {
    const geom = pill.monitor.get_geometry();
    const [, natSize] = pill.win.get_preferred_size();
    const w = Math.max(natSize.width, 180);
    const h = Math.max(natSize.height, 38);
    const x = geom.x + Math.round((geom.width - w) / 2);
    const y = geom.y + geom.height - h - BOTTOM_MARGIN;
    pill.win.move(x, y);
}

function rebuildPills() {
    for (const p of pills) {
        p.win.destroy();
    }
    pills = [];
    const disp = Gdk.Display.get_default();
    const n = disp.get_n_monitors();
    for (let i = 0; i < n; i++) {
        pills.push(createPillForMonitor(disp.get_monitor(i)));
    }
    applyState(currentState);
}

function clearTimers() {
    if (pulseTimerId > 0) {
        GLib.source_remove(pulseTimerId);
        pulseTimerId = 0;
    }
    if (watchdogTimerId > 0) {
        GLib.source_remove(watchdogTimerId);
        watchdogTimerId = 0;
    }
}

function applyState(state) {
    currentState = state;
    clearTimers();

    if (state === 'idle') {
        for (const p of pills) {
            p.win.hide();
        }
        return;
    }

    pulseDim = false;
    for (const p of pills) {
        const boxCtx = p.box.get_style_context();
        const dotCtx = p.dot.get_style_context();
        boxCtx.remove_class('recording');
        boxCtx.remove_class('transcribing');
        dotCtx.remove_class('recording');
        dotCtx.remove_class('transcribing');
        dotCtx.remove_class('dim');

        if (state === 'recording') {
            boxCtx.add_class('recording');
            dotCtx.add_class('recording');
            p.text.set_label('正在语音输入…');
            p.hint.set_label(`${SHORTCUT_LABEL} 结束`);
            p.hint.show();
        } else if (state === 'transcribing') {
            boxCtx.add_class('transcribing');
            dotCtx.add_class('transcribing');
            p.text.set_label('正在转文字…');
            p.hint.hide();
        }

        p.win.show_all();
        if (state === 'transcribing') {
            p.hint.hide();
        }
        positionPill(p);
        p.win.input_shape_combine_region(new cairo.Region());
    }

    if (state === 'recording') {
        pulseTimerId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 550, () => {
            if (currentState !== 'recording') {
                pulseTimerId = 0;
                return GLib.SOURCE_REMOVE;
            }
            pulseDim = !pulseDim;
            for (const p of pills) {
                const dotCtx = p.dot.get_style_context();
                if (pulseDim) dotCtx.add_class('dim');
                else dotCtx.remove_class('dim');
            }
            return GLib.SOURCE_CONTINUE;
        });
        watchdogTimerId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 600, () => {
            watchdogTimerId = 0;
            applyState('idle');
            return GLib.SOURCE_REMOVE;
        });
    } else if (state === 'transcribing') {
        watchdogTimerId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 30, () => {
            watchdogTimerId = 0;
            applyState('idle');
            return GLib.SOURCE_REMOVE;
        });
    }
}

const display = Gdk.Display.get_default();
display.connect('monitor-added', rebuildPills);
display.connect('monitor-removed', rebuildPills);
rebuildPills();

if (ARGV.includes('--demo')) {
    applyState('recording');
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 900, () => {
        applyState('transcribing');
        return GLib.SOURCE_REMOVE;
    });
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1600, () => {
        applyState('idle');
        Gtk.main_quit();
        return GLib.SOURCE_REMOVE;
    });
    Gtk.main();
} else {
    GLib.mkdir_with_parents(GLib.path_get_dirname(LOG_FILE), 0o755);

    let subproc = null;
    function startWatcher() {
        const cmd = [
            '/usr/bin/bash',
            '-c',
            'tail -F -n 0 "$1" 2>/dev/null | grep --line-buffered -E "tray apply: icon=resources/|Operation cancellation completed|Initializing database"',
            '_',
            LOG_FILE,
        ];
        subproc = Gio.Subprocess.new(cmd, Gio.SubprocessFlags.STDOUT_PIPE);
        const stdout = subproc.get_stdout_pipe();
        const stream = new Gio.DataInputStream({ base_stream: stdout });

        function readNext() {
            stream.read_line_async(GLib.PRIORITY_DEFAULT, null, (src, res) => {
                let lineBytes = null;
                try {
                    [lineBytes] = src.read_line_finish_utf8(res);
                } catch (_e) {
                    lineBytes = null;
                }
                if (lineBytes === null) {
                    applyState('idle');
                    GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 2, () => {
                        startWatcher();
                        return GLib.SOURCE_REMOVE;
                    });
                    return;
                }
                if (lineBytes.includes('tray apply: icon=resources/') && lineBytes.includes('recording')) {
                    applyState('recording');
                } else if (lineBytes.includes('tray apply: icon=resources/') && lineBytes.includes('transcribing')) {
                    applyState('transcribing');
                } else if (
                    (lineBytes.includes('tray apply: icon=resources/') &&
                        (lineBytes.includes('handy') || lineBytes.includes('tray_idle'))) ||
                    lineBytes.includes('Operation cancellation completed') ||
                    lineBytes.includes('Initializing database')
                ) {
                    applyState('idle');
                }
                readNext();
            });
        }
        readNext();
    }

    const cleanup = () => {
        applyState('idle');
        if (subproc) {
            try { subproc.force_exit(); } catch (_e) {}
        }
        Gtk.main_quit();
        return GLib.SOURCE_REMOVE;
    };
    GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, 15, cleanup);
    GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, 2, cleanup);

    startWatcher();
    Gtk.main();
}
