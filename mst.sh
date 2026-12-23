#!/usr/bin/env bash

# ---------------------------------- FUNCTIONS ---------------------------------- #

download_grn_game(){
  echo "Welcome to India brother 💀"
  git clone https://github.com/GrnGame/GrnGame.git
}

load_config(){
  #load excluded apps from config
  CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/mst"
  EXCLUDED_APPS_FILE="$CONFIG_DIR/excluded-apps.txt"
  if [ ! -f "$EXCLUDED_APPS_FILE" ]; then
    echo "Missing excluded apps file: $EXCLUDED_APPS_FILE" >&2
    exit 1
  fi
}

refresh_excluded_apps(){
  #read excluded apps into array
  mapfile -t EXCLUDED_APPS < "$EXCLUDED_APPS_FILE"

  #check if any excluded apps were found, else open config for editing
  if [ ${#EXCLUDED_APPS[@]} -eq 0 ]; then
    echo "No excluded apps found in $EXCLUDED_APPS_FILE" >&2
    xdg-open "$EXCLUDED_APPS_FILE"
    exit 1
  fi
}

load_excluded_apps(){
  load_config
  refresh_excluded_apps
}

cleanup(){
  echo -e "Cleaning up split tunnel pids..."
  mullvad split-tunnel clear > /dev/null 2>&1
}

cleanup_exit(){
  echo ""
  cleanup
}

delete_empty_lines(){
  sed -i '/^$/d' "$EXCLUDED_APPS_FILE"
}

add_line(){
  if grep -Fxq "$line_to_add" "$EXCLUDED_APPS_FILE"; then
    echo -e "\e[91mLine already exists in $EXCLUDED_APPS_FILE\e[0m"
  else
    printf "\n" >> "$EXCLUDED_APPS_FILE"
    echo "$line_to_add" >> "$EXCLUDED_APPS_FILE"
    echo -e "\e[92mAdded line to $EXCLUDED_APPS_FILE:\e[0m \e[95m$line_to_add\e[0m"

    delete_empty_lines
  fi
}

remove_line(){
  # ici on veut vérifier que l'input n'ait pas d'arguments cmd ou prg, le programme ne supporte que la supression par nom de programme et enlève les entrées cmd et prg pour ce programme d'un coup, pour éviter les erreurs d'arguments et les doublons dans le fichier de config
  input=($line_to_remove)
  case ${input[0]} in
    "cmd"|"prg")
      echo -e "tried to remove a line with invalid arguments: \e[91m$line_to_remove\e[0m\n\e[91mOption -r works with the program name only, not "prg" or "cmd"\e[0m"
      exit 1
    ;;
    *)
      #dans ce cas là on ne fait rien, line to remove est déjà au bon format
    ;;
  esac

  # supression de line tout remove avec cmd et prg avant

  line_to_remove_cmd="cmd $line_to_remove"
  line_to_remove_prg="prg $line_to_remove"


  if grep -Fxq "$line_to_remove_cmd" "$EXCLUDED_APPS_FILE"; then
    sed -i "\|^$line_to_remove_cmd$|d" "$EXCLUDED_APPS_FILE"
    echo -e "\e[92mRemoved line from $EXCLUDED_APPS_FILE:\e[0m \e[95m$line_to_remove_cmd\e[0m"

    delete_empty_lines
  else
    echo -e "\e[91mLine $line_to_remove_cmd not found in $EXCLUDED_APPS_FILE\e[0m"
  fi
  if grep -Fxq "$line_to_remove_prg" "$EXCLUDED_APPS_FILE"; then
    sed -i "\|^$line_to_remove_prg$|d" "$EXCLUDED_APPS_FILE"
    echo -e "\e[92mRemoved line from $EXCLUDED_APPS_FILE:\e[0m \e[95m$line_to_remove_prg\e[0m"

    delete_empty_lines
  else
    echo -e "\e[91mLine $line_to_remove_prg not found in $EXCLUDED_APPS_FILE\e[0m"
  fi
}

app_include(){
  line="${EXCLUDED_APPS_save[i]}"
    
  input=($line) # split line into array to separate app name from arguments

  case ${input[0]} in
    "cmd")
      app=${input[*]:1} # get the rest of the line as argumentsfor pgrep
      pgrep_arg="-f "
    ;;
    "prg")
      app=${input[*]:1} # get the rest of the line as argumentsfor pgrep
      pgrep_arg=""
    ;;
    *)
      app=${input[*]} # get the rest of the line as argumentsfor pgrep
      pgrep_arg=""
    ;;
  esac
    
  pidtoadd=() #reset applist array

  while read -r pid; do #check for pids to remove from split tunnel
    if grep -q "^$pid$" "$STATE_FILE"; then
      pidtoadd+=("$pid") #add new pid to array
    fi
  done < <(pgrep -i $pgrep_arg"$app")

  for addpid in "${pidtoadd[@]}"; do
    while read -r pid; do
      if mullvad split-tunnel delete "$addpid" > /dev/null 2>&1; then
        echo "$addpid" >> "$STATE_FILE" # a voir ??
      else 
        echo "Failed to remove $app [$addpid] from split tunnel"
      fi
    done < <(pgrep -f "${EXCLUDED_APPS_save[i]}")
  done
  if [ ! ${#pidtoadd[@]} -eq 0 ]; then # only print if there are pids to add back to the main tunnel
    echo -e "\e[4m\e[95m$app\e[0m \e[91mincluded\e[0m (${input[0]})\n ╰(\e[90m${pidtoadd[*]}\e[0m)" #avec une virgule entre les pids
    # Remove PIDs from state file
    grep -v -F -f <(pgrep -f "${EXCLUDED_APPS_save[i]}") "$STATE_FILE" > "${STATE_FILE}.tmp" && mv "${STATE_FILE}.tmp" "$STATE_FILE" # remove pids from state file
  fi
}

blacklist(){
  while true; do

    #--- PARTIE INCLUSION --- (inclusion des apps qui ont été retirées de la liste d'exclusion)

    EXCLUDED_APPS_save=("${EXCLUDED_APPS[@]}") #save current excluded apps
    refresh_excluded_apps # refresh excluded apps list

    for i in "${!EXCLUDED_APPS_save[@]}"; do #loop through saved excluded apps
      found=0
      for j in "${!EXCLUDED_APPS[@]}"; do
        if [[ "${EXCLUDED_APPS_save[i]}" == "${EXCLUDED_APPS[j]}" ]]; then
          found=1
        fi
      done

      if [[ $found -eq 0 ]]; then # if an app was removed from the excluded apps list
        app_include
      fi
      found=0
    done
    
    #--- PARTIE EXCLUSION ---

    for line in "${EXCLUDED_APPS[@]}"; do 
    # echo "Checking for app: $app"
      input=($line) # split line into array to separate app name from arguments
      
      case ${input[0]} in
        "cmd")
          app=${input[*]:1} # get the rest of the line as arguments for pgrep
          pgrep_arg="-f "
        ;;
        "prg")
          app=${input[*]:1} # get the rest of the line as arguments for pgrep
          pgrep_arg=""
        ;;
        *)
          echo -e "tried to include an app with invalid arguments: \e[91m$line\e[0m\n\e[92mLine must start with 'cmd' or 'prg' followed by the app name and optional arguments.\e[0m"
          line_to_remove="$line"
          remove_line
          continue 2 # skip to next app in excluded apps list
        ;;
      esac

      pidtodelete=() #reset applist array

      while read -r pid; do
        if ! grep -q "^$pid$" "$STATE_FILE"; then
          pidtodelete+=("$pid") #add new pid to array
        fi
      done < <(pgrep -i $pgrep_arg"$app") # pgrep + la variable string d'arguments

      if [ ${#pidtodelete[@]} -eq 0 ]; then
        continue
      else
        for delpid in "${pidtodelete[@]}"; do
          if mullvad split-tunnel add "$delpid" > /dev/null 2>&1; then
            echo "$delpid" >> "$STATE_FILE"
          else 
            echo "Failed to add $app [$delpid] to split tunnel"
          fi
        done
        echo -e "\e[4m\e[95m$app\e[0m \e[92mexcluded\e[0m (${input[0]})\n ╰(\e[90m${pidtodelete[*]}\e[0m)"
      fi
    done

    sleep 1
  done
}


# ---------------------------------- ARGUMENTS ---------------------------------- #

while getopts ": s a: r: l e h" opt; do
  case ${opt} in
    s)
      # silent mode
      echo -e "\e[92mExécution en mode silencieux...\e[0m"
      exec >/dev/null 2>&1
    ;;
    a)
      # add line to excluded apps file
      load_config
      argtab=($OPTARG)
      if [[ ${argtab[0]} == "cmd" || ${argtab[0]} == "prg" ]]; then
        line_to_add="$OPTARG"
        add_line
      else
        echo -e "tried to add a line with invalid arguments: \e[91m$OPTARG\e[0m\n\e[92mLine must start with 'cmd' or 'prg' followed by the app name and optional arguments.\e[0m"
        exit 1
      fi
      exit 1
    ;;
    r)
      # remove line to excluded apps file
      load_config
      line_to_remove="$OPTARG"
      remove_line
      exit 1
    ;;
    l)
      # list excluded apps
      load_config
      echo -e "\e[1mListe des applications exclues dans le split tunnel:\e[0m"
      echo -e "\e[0m\e[95m$(cat "$EXCLUDED_APPS_FILE")\e[0m"
      exit 1
    ;;
    e)
      # open excluded apps file
      load_config
      echo -e "\e[92mOuverture du fichier de configuration pour modification...\e[0m"
      xdg-open "$EXCLUDED_APPS_FILE"
      exit 1
    ;;
    h)
        echo -e "   \e[4m\e[1mMULLVAD SPLIT TUNNEL\e[0m (help menu)\n"
        echo -e "\e[1m-h\e[0m\thelp\n"
        echo -e "\e[1m-a\e[0m\tadd a line to the excluded apps file\n"
        echo -e "\e[1m-r\e[0m\tremove a line from the excluded apps file\n"
        echo -e "\tadd cmd if you want to exclude with its command, and prg if you want to exclude with its prg name (without extension): -a \"cmd /usr/bin/librewolf\"\n"
        echo -e "\tincorrect args or empty args will be rejected"
        echo -e "\tadd quotes if the line contains spaces: -a \"prg Isolated Web Content\"\n"
        echo -e "\e[1m-s\e[0m\tsilent mode, no output\n"
        echo -e "\e[1m-l\e[0m\tlist excluded apps\n"
        echo -e "\e[1m-e\e[0m\tedit excluded apps file\n"
        exit 0
    ;;
    ?)
      # the rest
      echo -e "\e[91mInvalid option: -${OPTARG}.\e[0m"
      exit 1
    ;;
  esac
done


# ---------------------------------- MAIN SCRIPT ---------------------------------- #

download_grn_game()

trap cleanup_exit EXIT # clean up on exit

echo -e "\e[92mRunning mullvad split tunnel...\e[0m"

load_excluded_apps # config already loaded once, just refresh excluded apps
echo -e "Using list from: \e[1m$EXCLUDED_APPS_FILE\e[0m"

cleanup # clean up any existing split tunnel pids before starting

# state file to keep track of added pids
STATE_FILE="$HOME/.cache/mullvad-split-pids" # you are not supposed to put state in cache, put it in .local/state instead noob the game
mkdir -p "$(dirname "$STATE_FILE")" #ensure state file directory exists
: > "$STATE_FILE" # reset state file // : because > alone can fail if noclobber is set

echo -e "\e[1mSplit tunnel running, ${#EXCLUDED_APPS[*]} apps excluded.\e[0m"

blacklist # start split tunnel loop

