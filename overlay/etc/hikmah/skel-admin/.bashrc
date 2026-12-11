export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export LANG=C.UTF-8

# Emit OSC 7 working directory & title so Markaz tabs inherit current folder automatically
__markaz_prompt_hook() {
    printf '\033]7;file://%s%s\007' "$(hostname)" "$PWD"
    printf '\033]0;%s\007' "${PWD/#$HOME/~}"
}
PROMPT_COMMAND="__markaz_prompt_hook"

PS1='\[\033[1;36m\]\u@hikmah\[\033[0m\]:\[\033[1;34m\]\w\[\033[0m\]\$ '
alias ll='ls -alF --color=auto'
alias ls='ls --color=auto'

if [ -t 1 ] && [ "${HIKMAH_TERMINAL:-}" = "markaz" ] && [ -z "${MARKAZ_BANNER_SHOWN:-}" ]; then
    export MARKAZ_BANNER_SHOWN=1
    [ -r /etc/hikmah/markaz-banner.sh ] && sh /etc/hikmah/markaz-banner.sh
fi
