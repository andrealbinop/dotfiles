if status is-interactive
    function agy --wraps agy --description "Run agy with managed settings"
        set --local config_home (set -q XDG_CONFIG_HOME; and echo $XDG_CONFIG_HOME; or echo "$HOME/.config")
        set --local settings_file "$config_home/agy/settings.json"
        if test -f "$settings_file"
            command agy --settings "$settings_file" $argv
        else
            command agy $argv
        end
    end
end
