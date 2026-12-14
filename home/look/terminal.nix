# Terminal setup in the bar's palette (palette.nix): kitty (with its splits and tabs instead
# of tmux) and the zsh prompt.
# The drop-down terminal (class "dropterm") is in home/hyprland.nix.
{ lib, pkgs, ... }:
let
  p = import ./palette.nix;

  # kitty's shortcuts, each with a group and a line for the cheat sheet (Alt+/, the bar's
  # Shortcuts.qml): one list feeds both kitty.conf and ~/.config/shortcuts/kitty.json, so the
  # sheet can't drift from what's bound. Pane traversal is h/t/s (Programmer Dvorak's
  # right-hand home row) and the arrows; `show` is the key as written on the sheet.
  kittyBinds = [
    { keys = [ "ctrl+a>a" "ctrl+a>ctrl+s" ]; action = "send_key ctrl+a"; group = "Prefix"; show = "Ctrl+A a"; text = "Send a plain Ctrl+A"; }

    # Side by side (tmux -h) / one above the other (-v), in the current pane's directory.
    { keys = [ "ctrl+a>v" "ctrl+a>1" "ctrl+a>%" ]; action = "launch --location=vsplit --cwd=current"; group = "Splits"; show = "Ctrl+A v"; text = "Split side by side (also 1, %)"; }
    { keys = [ "ctrl+a>b" "ctrl+a>_" "ctrl+a>\"" ]; action = "launch --location=hsplit --cwd=current"; group = "Splits"; show = "Ctrl+A b"; text = "Split one above the other (also _, \")"; }
    { keys = [ "ctrl+a>h" "ctrl+a>left" ]; action = "neighboring_window left"; group = "Splits"; show = "Ctrl+A h / ←"; text = "Focus the split on the left"; }
    { keys = [ "ctrl+a>t" "ctrl+a>down" ]; action = "neighboring_window bottom"; group = "Splits"; show = "Ctrl+A t / ↓"; text = "Focus the split below"; }
    { keys = [ "ctrl+a>up" ]; action = "neighboring_window top"; group = "Splits"; show = "Ctrl+A ↑"; text = "Focus the split above"; }
    { keys = [ "ctrl+a>s" "ctrl+a>right" ]; action = "neighboring_window right"; group = "Splits"; show = "Ctrl+A s / →"; text = "Focus the split on the right"; }
    { keys = [ "ctrl+a>o" ]; action = "next_window"; group = "Splits"; show = "Ctrl+A o"; text = "Next split"; }
    { keys = [ "ctrl+a>m" ]; action = "goto_layout fat"; group = "Splits"; show = "Ctrl+A m"; text = "Main layout (60 % on top)"; }
    { keys = [ "ctrl+a>z" ]; action = "toggle_layout stack"; group = "Splits"; show = "Ctrl+A z"; text = "Zoom the split (toggle)"; }
    { keys = [ "ctrl+a>x" ]; action = "close_window"; group = "Splits"; show = "Ctrl+A x"; text = "Close the split"; }
    { keys = [ "ctrl+a>d" ]; action = "detach_window new-tab"; group = "Splits"; show = "Ctrl+A d"; text = "Move the split to a new tab"; }

    # Tabs (tmux windows): c in this directory, j in ~, J asks for a name.
    { keys = [ "ctrl+a>c" ]; action = "new_tab_with_cwd"; group = "Tabs"; show = "Ctrl+A c"; text = "New tab here"; }
    { keys = [ "ctrl+a>j" ]; action = "new_tab"; group = "Tabs"; show = "Ctrl+A j"; text = "New tab in ~"; }
    { keys = [ "ctrl+a>shift+j" ]; action = "combine : new_tab : set_tab_title"; group = "Tabs"; show = "Ctrl+A J"; text = "New tab, ask for a name"; }
    { keys = [ "ctrl+a>," ]; action = "set_tab_title"; group = "Tabs"; show = "Ctrl+A ,"; text = "Rename the tab"; }
    { keys = [ "ctrl+a>n" ]; action = "next_tab"; group = "Tabs"; show = "Ctrl+A n"; text = "Next tab"; }
    { keys = [ "ctrl+a>p" ]; action = "previous_tab"; group = "Tabs"; show = "Ctrl+A p"; text = "Previous tab"; }
    { keys = [ "ctrl+a>l" ]; action = "goto_tab -1"; group = "Tabs"; show = "Ctrl+A l"; text = "Last used tab"; }
    { keys = [ "ctrl+a>&" ]; action = "close_tab"; group = "Tabs"; show = "Ctrl+A &"; text = "Close the tab"; }
  ] ++ map (n: {
    keys = [ "ctrl+a>${toString n}" ]; action = "goto_tab ${toString n}";
    group = "Tabs"; show = "Ctrl+A 2…9"; text = "Go to tab 2…9";
  }) (lib.range 2 9) ++ [
    # Copy mode: the scrollback in the pager (less: / searches, v opens $EDITOR there).
    { keys = [ "ctrl+a>[" ]; action = "show_scrollback"; group = "Other"; show = "Ctrl+A ["; text = "Scrollback in the pager (copy mode)"; }
    { keys = [ "ctrl+a>r" ]; action = "load_config_file"; group = "Other"; show = "Ctrl+A r"; text = "Reload the kitty config"; }
  ];
in
{
  # The cheat sheet's kitty section (duplicates, like "Go to tab 2…9", collapse there).
  xdg.configFile."shortcuts/kitty.json".text = builtins.toJSON {
    title = "kitty";
    entries = map (b: { inherit (b) group text; keys = b.show; }) kittyBinds;
  };

  # Session persistence without tmux's screen: `zmx attach <name>` starts or reattaches a
  # shell that survives closing its window (Ctrl+\ detaches). It passes the output through,
  # so kitty's own scrollback (pixel scrolling) still works. The drop-down runs "drop".
  home.packages = [ pkgs.zmx ];

  # ---- kitty (0.49) ------------------------------------------------------------------------
  # Commands go after the options (`kitty --class x cmd args`): kitty has no -e.
  programs.kitty = {
    enable = true;
    # Its titles would be the whole command line; zsh sets short ones (below).
    shellIntegration.mode = "no-rc no-title";
    font = { name = "JetBrains Mono"; size = 12; };
    settings = {
      window_padding_width = "12 14"; # vertical, horizontal (pt)
      hide_window_decorations = true;
      background_opacity = "0.96";
      confirm_os_window_close = 0; # no "close this window?" over a running agent
      # Hyprland sizes the windows. Remembering would also bring back a kitty closed while
      # maximized (mainMod + f) maximized: every new one then opened without gaps.
      remember_window_size = false;
      enable_audio_bell = false;
      update_check_interval = 0;

      # Reflow right away after a resize (mainMod + f, a split moving) instead of 0.1 s later:
      # Hyprland resizes in one step, so there is no live drag to batch up.
      resize_debounce_time = "0 0";

      cursor_shape = "block";
      scrollback_lines = 10000;

      background = p.base;
      foreground = p.textPrimary;
      cursor = p.accent;
      cursor_text_color = p.base;
      selection_background = p.accentBg;
      selection_foreground = p.accent;
      url_color = p.accent;

      # Splits and tabs instead of tmux (keys below). New panes split the current one; fat is
      # the 60 % main-pane layout (Ctrl+A m), stack the zoomed pane (Ctrl+A z).
      enabled_layouts = "splits,fat:bias=60,stack";
      window_border_width = "1px";
      draw_minimal_borders = true;
      active_border_color = p.accent;
      inactive_border_color = p.borderSubtle;
      bell_border_color = p.warning;

      # Tab bar at the bottom like tmux's status line: " 1 zsh ".
      tab_bar_edge = "bottom";
      tab_bar_min_tabs = 1; # always, like tmux's status line (kitty's default: from two tabs)
      # Inside the window's padding, as tmux's status line was: kitty draws the bar outside
      # it, flush with the window's edges.
      tab_bar_margin_width = 14;
      tab_bar_margin_height = "12 0"; # from the window's edge, from the text above
      tab_bar_style = "separator";
      tab_separator = "\"\"";
      # Quoted: kitty strips a bare value's spaces, which left the lime block tight on the text.
      tab_title_template = "\" {index} {title} \"";
      tab_bar_background = p.base;
      # Without it kitty paints the side margins in the colour of the tab next to them, so the
      # active first tab's lime ran out to the window's edge.
      tab_bar_margin_color = p.base;
      active_tab_background = p.accentBg;
      active_tab_foreground = p.accent;
      active_tab_font_style = "normal";
      inactive_tab_background = p.base;
      inactive_tab_foreground = p.textSecondary;
      inactive_tab_font_style = "normal";

      color0 = "#1b2028"; color1 = "#f2706a"; color2 = "#c5f36a"; color3 = "#f5a524";
      color4 = "#82aaff"; color5 = "#c4a7ff"; color6 = "#7dd3c8"; color7 = "#8a919b";
      color8 = "#5f6670"; color9 = "#ff8f8a"; color10 = "#d8fa94"; color11 = "#ffc15c";
      color12 = "#a5c2ff"; color13 = "#d9c6ff"; color14 = "#a3e6dd"; color15 = "#eef0f3";
    };

    # The old tmux binds, behind the same Ctrl+A prefix (kittyBinds below, which also feed the
    # Alt+/ cheat sheet).
    keybindings = lib.listToAttrs (lib.concatMap
      (b: map (k: lib.nameValuePair k b.action) b.keys) kittyBinds);
  };

  # ---- zsh prompt -------------------------------------------------------------------------
  # Sourced after oh-my-zsh (which provides git_prompt_info and git_prompt_ahead and enables
  # prompt_subst; its own theme is off). One line: dir · branch · markers · ❯.
  xdg.configFile."zsh/prompt.zsh".text = ''
    # Generated by Home Manager (terminal.nix) from theme/palette.nix.
    ZSH_THEME_GIT_PROMPT_PREFIX=" %F{${p.magenta}}"
    ZSH_THEME_GIT_PROMPT_SUFFIX="%f"
    ZSH_THEME_GIT_PROMPT_DIRTY="%F{${p.warning}}*"
    ZSH_THEME_GIT_PROMPT_CLEAN=""
    ZSH_THEME_GIT_PROMPT_AHEAD="%F{${p.warning}}↑%f"
    PROMPT='%F{${p.blue}}%~%f$(git_prompt_info)$(git_prompt_ahead) %(?.%F{${p.accent}}.%F{${p.error}})❯%f '
    RPROMPT=""
  '';

  programs.zsh.oh-my-zsh.theme = "";
  programs.zsh.initContent = ''
    source ''${XDG_CONFIG_HOME:-$HOME/.config}/zsh/prompt.zsh

    # Short window titles for kitty's tabs, as tmux named its windows: the command's name
    # while it runs (nvim, ssh, claude), the folder while the prompt waits. oh-my-zsh's and
    # kitty's own titles (the whole command line) are off: DISABLE_AUTO_TITLE, no-title.
    _short_title_precmd() { print -Pn '\e]2;%1~\a' }
    _short_title_preexec() { print -rn -- $'\e]2;'"''${''${(z)1}[1]:t}"$'\a' }
    autoload -Uz add-zsh-hook
    add-zsh-hook precmd _short_title_precmd
    add-zsh-hook preexec _short_title_preexec
  '';
  programs.zsh.sessionVariables.DISABLE_AUTO_TITLE = "true";
}
