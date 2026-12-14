import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import St from 'gi://St';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const DBUS_PATH = '/org/workstationkit/ClipBridge';
const DBUS_INTERFACE_XML = `
<node>
  <interface name="org.workstationkit.ClipBridge">
    <method name="Ping">
      <arg type="s" direction="out" name="status"/>
    </method>
    <method name="SetContent">
      <arg type="s" direction="in" name="mime"/>
      <arg type="s" direction="in" name="b64data"/>
      <arg type="b" direction="out" name="ok"/>
    </method>
    <method name="GetCurrent">
      <arg type="s" direction="out" name="mime"/>
      <arg type="s" direction="out" name="b64data"/>
    </method>
    <signal name="Changed">
      <arg type="s" name="mime"/>
      <arg type="s" name="b64data"/>
    </signal>
  </interface>
</node>`;

const MAX_BYTES = 5 * 1024 * 1024; // 5 MiB
const TEXT_MIMES = [
    'text/plain;charset=utf-8',
    'text/plain',
    'UTF8_STRING',
];

export default class ClipBridgeExtension extends Extension {
    enable() {
        this._clipboard = St.Clipboard.get_default();
        this._selection = global.display.get_selection();
        this._encoder = new TextEncoder();
        this._decoder = new TextDecoder('utf-8');

        this._lastMime = '';
        this._lastB64 = '';
        this._lastSetMime = '';
        this._lastSetB64 = '';
        this._debounceId = 0;

        this._dbus = Gio.DBusExportedObject.wrapJSObject(DBUS_INTERFACE_XML, this);
        this._dbus.export(Gio.DBus.session, DBUS_PATH);

        this._ownerChangedId = this._selection.connect(
            'owner-changed',
            (_selection, selectionType, _selectionSource) => {
                if (selectionType !== Meta.SelectionType.SELECTION_CLIPBOARD)
                    return;
                this._scheduleRead();
            }
        );

        // Seed initial state once enabled
        this._scheduleRead();
    }

    disable() {
        if (this._debounceId) {
            GLib.source_remove(this._debounceId);
            this._debounceId = 0;
        }
        if (this._ownerChangedId && this._selection) {
            this._selection.disconnect(this._ownerChangedId);
            this._ownerChangedId = 0;
        }
        if (this._dbus) {
            this._dbus.unexport();
            this._dbus = null;
        }
        this._selection = null;
        this._clipboard = null;
        this._encoder = null;
        this._decoder = null;
    }

    Ping() {
        return 'ok';
    }

    GetCurrent() {
        return [this._lastMime, this._lastB64];
    }

    SetContent(mime, b64data) {
        try {
            if (!this._clipboard || !b64data)
                return false;

            const raw = GLib.base64_decode(b64data);
            if (!raw || raw.length === 0 || raw.length > MAX_BYTES)
                return false;

            this._lastSetMime = mime;
            this._lastSetB64 = b64data;
            this._lastMime = mime;
            this._lastB64 = b64data;

            if (mime === 'text/plain') {
                const text = this._decoder.decode(raw);
                this._clipboard.set_text(St.ClipboardType.CLIPBOARD, text);
                return true;
            }
            if (mime === 'image/png') {
                this._clipboard.set_content(
                    St.ClipboardType.CLIPBOARD,
                    'image/png',
                    new GLib.Bytes(raw)
                );
                return true;
            }
            return false;
        } catch (e) {
            console.error('[clip-bridge] SetContent failed:', e);
            return false;
        }
    }

    _scheduleRead() {
        if (this._debounceId) {
            GLib.source_remove(this._debounceId);
            this._debounceId = 0;
        }
        this._debounceId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 60, () => {
            this._debounceId = 0;
            this._readClipboard();
            return GLib.SOURCE_REMOVE;
        });
    }

    _readClipboard() {
        if (!this._clipboard)
            return;

        let mimes = [];
        try {
            mimes = this._clipboard.get_mimetypes(St.ClipboardType.CLIPBOARD) || [];
        } catch (e) {
            console.error('[clip-bridge] get_mimetypes failed:', e);
            return;
        }

        const hasText = TEXT_MIMES.some(m => mimes.includes(m));
        if (hasText) {
            this._clipboard.get_text(St.ClipboardType.CLIPBOARD, (_clip, text) => {
                if (!this._dbus || !text)
                    return;
                const raw = this._encoder.encode(text);
                if (raw.length === 0 || raw.length > MAX_BYTES)
                    return;
                const b64 = GLib.base64_encode(raw);
                this._emitIfChanged('text/plain', b64);
            });
            return;
        }

        if (mimes.includes('image/png')) {
            this._clipboard.get_content(St.ClipboardType.CLIPBOARD, 'image/png', (_clip, bytes) => {
                if (!this._dbus || !bytes)
                    return;
                const raw = bytes.get_data();
                if (!raw || raw.length === 0 || raw.length > MAX_BYTES)
                    return;
                const b64 = GLib.base64_encode(raw);
                this._emitIfChanged('image/png', b64);
            });
        }
    }

    _emitIfChanged(mime, b64) {
        if (mime === this._lastSetMime && b64 === this._lastSetB64) {
            // Suppress echo from our own SetContent call
            this._lastSetMime = '';
            this._lastSetB64 = '';
            return;
        }
        if (mime === this._lastMime && b64 === this._lastB64)
            return;

        this._lastMime = mime;
        this._lastB64 = b64;

        try {
            this._dbus.emit_signal('Changed', new GLib.Variant('(ss)', [mime, b64]));
        } catch (e) {
            console.error('[clip-bridge] emit_signal failed:', e);
        }
    }
}
