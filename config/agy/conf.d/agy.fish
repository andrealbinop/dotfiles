if status is-interactive
    function agy --wraps agy --description "Run agy with managed settings"
        set --local settings_file "$XDG_CONFIG_HOME/agy/settings.json"
        if test -f "$settings_file"
            command agy --settings "$settings_file" $argv
        else
            command agy $argv
        end
    end
end
