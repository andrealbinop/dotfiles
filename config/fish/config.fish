if status is-interactive
    # Commands to run in interactive sessions can go here
    if type -q mise
        mise activate fish | source
    end

    set --global fish_prompt_pwd_dir_length 0
end
