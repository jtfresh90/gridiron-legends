set -e
cd /home/claude/gridiron-legends
git fetch -q --depth=1 --filter=blob:none origin gh-pages claudegodot
TR='Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01QzcwXzFQnT9vEBpnbTxFv1'
export GIT_INDEX_FILE=/tmp/h83/idx
add(){ git update-index --add --cacheinfo 100644,$(git hash-object -w "$1"),"$2"; }
rm -f $GIT_INDEX_FILE; git read-tree origin/claudegodot
git ls-files claudegodot | git update-index --force-remove --stdin
P=/tmp/godotgame
for f in $(cd $P; ls project.godot main.gd intro.gd main.tscn export_presets.cfg make_editor.py assets/*.glb assets/*.json assets/*.mp3 assets/fan_*.png assets/field_*.png assets/helmet_*.png assets/logo_*.png assets/player_*.png assets/*.glb.import assets/env_*.import assets/people_*.import stadiums/* stadiums/.gdignore | sort -u); do add $P/$f claudegodot/$f; done
: > /tmp/h83/gdignore
add /tmp/h83/gdignore claudegodot/tools/.gdignore
for f in export.py shell.tpl.js field.js site_.py t_full.py t_intro.py intro_shots.sh publish.sh; do add /tmp/h83/$f claudegodot/tools/$f; done
C=$(git commit-tree $(git write-tree --missing-ok) -p origin/claudegodot -m "claudegodot: pre-game intro (flyover, warmups, tunnels, coin toss, kickoff)

$TR")
git push -q origin $C:refs/heads/claudegodot && echo pushed source
rm -f $GIT_INDEX_FILE; git read-tree origin/gh-pages
for f in $P/web/*; do add $f claudegodot/$(basename $f); done
for f in $P/stadiums/*; do add $f claudegodot/stadiums/$(basename $f); done
add /tmp/h83/ed/index.html claudegodot/editor/index.html
T=$(git write-tree --missing-ok)
[ $(git diff-tree -r --name-only origin/gh-pages $T | grep -vc '^claudegodot/') = 0 ] || { echo "changes outside claudegodot"; exit 1; }
C=$(git commit-tree $T -p origin/gh-pages -m "claudegodot: pre-game intro

$TR")
git push -q origin $C:refs/heads/gh-pages && echo pushed web
