// Opened with `mod.open` it is a launcher: it starts lazygit in the focused terminal's folder,
// shows it in a dialog and closes itself; opened again while lazygit runs, it ends it.
// Inside that dialog it is the title bar (props: { bar, terminal }).
// Nothing can hand the keyboard to a terminal in an overlay, so the title bar takes it and
// forwards keys to lazygit until a click on the terminal gives the terminal the keyboard itself.

import { View, div } from "gpui-kit";
import { h_flex } from "gpui-base";
import { checking, closeOverlay, focused, hc, notify, openOverlay, props, run, setShared, shared, spaces, terminals, theme } from "herdr";

const KEY = "lazygit-float";

export default class LazygitFloat extends View {
  init(_props, cx) {
    const p = props() ?? {};
    if (p.bar) {
      this.handle = cx.focus_handle();
      this.handle.focus();
      // The dialog takes the keyboard after its blocks start, so keep asking until it holds.
      let tries = 0;
      this.focusing = cx.timer.every(50, () => {
        if (!this.handle.is_focused()) this.handle.focus();
        setShared("lazygit-float.debug", { tries, focused: this.handle.is_focused() });
        if (++tries >= 20) this.focusing.cancel?.();
      });
      return;
    }
    if (checking() || !p.overlay) return;
    // Closing the launcher cancels its pending calls, so it closes only once the dialog is open.
    cx.spawn(async () => {
      try {
        await this.toggle();
      } catch (e) {
        notify({ title: "Lazygit", body: String(e?.message ?? e), level: "error" });
      } finally {
        closeOverlay(p.overlay);
      }
    });
  }

  async toggle() {
    const open = shared(KEY);
    if (open && terminals().some((t) => t.address === open)) {
      setShared(KEY, null);
      run("terminal.kill", { terminal: open });
      return;
    }

    const f = focused();
    const machine = spaces().find((s) => s.id === f?.space)?.machine ?? null;
    const args = ["run", "--bg", "--json", "--no-parent", "--rm"];
    if (machine) args.push("--on", machine);
    if (f?.cwd) args.push("--cwd", f.cwd);
    args.push("--", "lazygit");
    const r = await hc(args);
    const address = JSON.parse(r.stdout).address;
    if (!address) throw new Error(r.stderr || r.stdout);

    setShared(KEY, address);
    openOverlay({
      kind: "dialog",
      width: 0.85,
      height: 0.85,
      layout: {
        type: "column",
        children: [
          { type: "block", size: { px: 28 }, content: { mod: KEY, props: { bar: true, terminal: address } } },
          { type: "block", content: { terminal: address } },
        ],
      },
    });
  }

  // A click beside the dialog closes it without ending lazygit.
  async close() {
    const { bar, terminal } = props() ?? {};
    if (!bar) return;
    if (shared(KEY) === terminal) setShared(KEY, null);
    run("terminal.kill", { terminal });
  }

  render() {
    const t = theme();
    const { bar, terminal } = props() ?? {};
    if (!bar) return div();
    const cwd = terminals().find((x) => x.address === terminal)?.cwd ?? "";
    return h_flex()
      .id("bar")
      .track_focus(this.handle)
      .on_key_down((e, cx) => {
        setShared("lazygit-float.key", { keystroke: e.keystroke, key: e.key, terminal });
        run("terminal.send_key", { keys: e.keystroke, terminal });
        cx.stop_propagation();
      })
      .size_full()
      .px(10)
      .gap(8)
      .items_center()
      .bg(t.chrome)
      .border_b(1)
      .border_color(t.border)
      .text_size(12)
      .child(div().flex_none().font_semibold().text_color(t.foreground).child("lazygit"))
      .child(div().flex_1().truncate().text_color(t.dim).child(cwd))
      .child(
        div()
          .id("close")
          .px(8)
          .py(2)
          .rounded(5)
          .text_color(t.muted)
          .cursor_pointer()
          .hover((s) => s.bg(t.hover).text_color(t.foreground))
          .on_click(() => {
            setShared(KEY, null);
            run("terminal.kill", { terminal });
          })
          .child("✕"),
      );
  }
}
