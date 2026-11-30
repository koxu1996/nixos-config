# Terminal setup in the bar's palette (palette.nix): kitty, tmux and the zsh prompt.
# The drop-down terminal (class "dropterm") is in home/hyprland.nix.
{ pkgs, ... }:
let
  p = import ./palette.nix;
in
{
  # ---- kitty (0.49) ------------------------------------------------------------------------
  # Commands go after the options (`kitty --class x cmd args`): kitty has no -e.
  programs.kitty = {
    enable = true;
    font = { name = "JetBrains Mono"; size = 12; };
    settings = {
      window_padding_width = "12 14"; # vertical, horizontal (pt)
      hide_window_decorations = true;
      background_opacity = "0.96";
      confirm_os_window_close = 0; # no "close this window?" over tmux or a running agent
      # Hyprland sizes the windows. Remembering would also bring back a kitty closed while
      # maximized (mainMod + f) maximized: every new one then opened without gaps.
      remember_window_size = false;
      enable_audio_bell = false;
      update_check_interval = 0;

      cursor_shape = "block";
      scrollback_lines = 10000;

      background = p.base;
      foreground = p.textPrimary;
      cursor = p.accent;
      cursor_text_color = p.base;
      selection_background = p.accentBg;
      selection_foreground = p.accent;
      url_color = p.accent;

      # Tab bar (Ctrl+Shift+T opens a tab) in the bar's palette.
      tab_bar_style = "powerline";
      active_tab_background = p.accentBg;
      active_tab_foreground = p.accent;
      inactive_tab_background = p.raisedHigh;
      inactive_tab_foreground = p.textSecondary;

      color0 = "#1b2028"; color1 = "#f2706a"; color2 = "#c5f36a"; color3 = "#f5a524";
      color4 = "#82aaff"; color5 = "#c4a7ff"; color6 = "#7dd3c8"; color7 = "#8a919b";
      color8 = "#5f6670"; color9 = "#ff8f8a"; color10 = "#d8fa94"; color11 = "#ffc15c";
      color12 = "#a5c2ff"; color13 = "#d9c6ff"; color14 = "#a3e6dd"; color15 = "#eef0f3";
    };
  };

  # ---- tmux ---------------------------------------------------------------------------------
  # Personal binds carried over from the old ~/.tmux.conf; pane traversal is h/t/n/s
  # (Programmer Dvorak's right-hand home row).
  programs.tmux = {
    enable = true;
    terminal = "tmux-256color";
    escapeTime = 0;
    baseIndex = 1;
    mouse = true;
    focusEvents = true;
    prefix = "C-a";
    aggressiveResize = true;
    shell = "${pkgs.zsh}/bin/zsh";

    extraConfig = ''
      # ---- True colour from kitty ----
      set -as terminal-features ",xterm-kitty:RGB"
      set -as terminal-overrides ",xterm-kitty:Tc"
      set -g renumber-windows on

      # ---- Status line ----
      set -g status on
      set -g status-position bottom
      set -g status-style "bg=${p.base},fg=${p.textSecondary}"
      set -g status-left ""
      set -g status-right ""
      setw -g window-status-format " #I #W "
      setw -g window-status-style "fg=${p.textSecondary},bg=${p.base}"
      setw -g window-status-current-format " #I #W "
      setw -g window-status-current-style "fg=${p.accent},bg=${p.accentBg}"
      setw -g window-status-separator ""
      setw -g window-status-activity-style "fg=${p.warning},bg=default"
      setw -g window-status-bell-style "fg=${p.warning},bg=default"

      # ---- Panes ----
      set -g pane-border-style "fg=${p.borderSubtle}"
      set -g pane-active-border-style "fg=${p.accent}"
      set -g pane-border-lines single
      set -g pane-border-status off

      # ---- Messages, modes, copy-mode search ----
      set -g message-style "bg=${p.accentBg},fg=${p.accent}"
      set -g message-command-style "bg=${p.accentBg},fg=${p.accent}"
      setw -g mode-style "bg=${p.accentBg},fg=${p.accent}"
      setw -g copy-mode-match-style "bg=${p.accentBg},fg=${p.accent}"
      setw -g copy-mode-current-match-style "bg=${p.accent},fg=${p.base}"
      setw -g clock-mode-colour "${p.accent}"
      set -g display-panes-colour "${p.textDisabled}"
      set -g display-panes-active-colour "${p.accent}"
      set -g popup-style "bg=${p.raised}"
      set -g popup-border-style "fg=${p.border}"
      set -g popup-border-lines rounded

      # ---- Personal binds (from the old ~/.tmux.conf) ----
      # C-a prefix (above); C-s / a send the prefix to a nested session.
      bind-key C-s send-prefix
      bind-key a send-prefix

      # Splits and windows open in the current pane's directory.
      bind v split-window -h -c "#{pane_current_path}"
      bind b split-window -v -c "#{pane_current_path}"
      bind 1 split-window -h -c "#{pane_current_path}"
      bind _ split-window -v -c "#{pane_current_path}"
      bind '"' split-window -v -c "#{pane_current_path}"
      bind % split-window -h -c "#{pane_current_path}"
      bind c new-window -c "#{pane_current_path}"
      bind j new-window
      bind-key J command-prompt -p "Name of new window: " "new-window -n '%%'"

      # Pane traversal (h/t/n/s) and a 60 % main-horizontal layout.
      bind h select-pane -L
      bind t select-pane -D
      bind n select-pane -U
      bind s select-pane -R
      bind m set-window-option main-pane-height 60\; select-layout main-horizontal

      # Vi copy mode (only copy mode: the command prompt keeps emacs keys, as before):
      # v starts a selection, y copies it.
      setw -g mode-keys vi
      bind-key -T copy-mode-vi v send -X begin-selection
      bind-key -T copy-mode-vi y send -X copy-selection-and-cancel

      # Quiet activity / bells, automatic window names, shorter repeat.
      set -g visual-activity off
      set -g visual-bell off
      set -g visual-silence off
      setw -g monitor-activity off
      set -g bell-action none
      setw -g automatic-rename on
      set -g repeat-time 250

      bind r source-file ~/.config/tmux/tmux.conf \; display-message "Config reloaded..."
    '';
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
  '';
}
