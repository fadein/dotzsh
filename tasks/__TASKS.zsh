#!/bin/env zsh
#
# Version: 1.25
# Date: Thu Dec 10 2026
# Author:  Erik Falor <ewfalor@gmail.com>

# Instructions
#
# This file is like a parent class in an object-oriented program; it provides
# common features to each specialized task.  Don't change it without carefully
# considering how it will impact each child task.
#
# To create a new task called mytask:
#
# 0. $ cp EXAMPLE.zsh mytask.zsh
# 1. $ chmod +x mytask.zsh
# 2. $ vi mytask.zsh
#
# Within mytask.zsh you may define variables, functions and aliases that will
# be useful to you within the context of your task. There are four optional
# functions which you can define to help you achieve the desired environment.
# These functions are executed in this order:
#
#   * setup()
#   * spawn()
#   * env()
#   * cleanup()
#
# When launching a task from your shell, a hierarchy of Zsh processes are
# created. They isolate the task environment from your original shell
# environment, 
#
# Understanding their relationships helps you decide when/where certain setup
# tasks are best performed.  Considering the shells from the perspective of the
# task environment:
#
# ============================================================================
# STATE AND THE THREE PROCESSES
# ============================================================================
#
#   shell        runs, in order                    your changes live until
#   -----------  --------------------------------  -------------------------
#   Grandparent  nothing; it just waits            you exit the task shell
#   Parent       setup(), then spawn(),            the task shell exits
#                then cleanup()
#   Child        env(), then your prompt           you type exit
#
# Each is a separate zsh process, so "shared" has to mean one of three things:
#
#   Files and directories  genuinely shared.  A mkdir in setup() is visible in
#                          the child and still there for cleanup().
#
#   Environment variables  inherited downward, one way.  What setup() exports
#                          reaches the child and cleanup(); what env() exports
#                          reaches the child only, so cleanup() must not count
#                          on it.  Nothing exports upward: the grandparent
#                          keeps the environment it started with.
#
#   Anything else          process-local.  Shell options, aliases, functions,
#                          cwd and unexported variables live only in the shell
#                          that set them.  setup()'s cd does not move you: the
#                          child is put back into the grandparent's directory
#                          ($_KEEP_PWD), and a cd in env() vanishes with the
#                          child.
#
# Two consequences worth remembering:
#
#   - cleanup() runs in the Parent, beside the variables setup() set, not the
#     ones env() set.
#   - the task is not a subshell in the usual sense: while the child lives the
#     Parent sits in wait for it, which is what makes cleanup() reliable however
#     the child ends - exit, Ctrl-C, or a signal trapped in CLEANUP_TRAPS.
#
# Grandparent: Your original Zsh environment. It waits for you, unchanged, while
# you work in the task environment
#
# Parent: The functions `setup()`, `cleanup()`, and `spawn()` are run here.
# Variables, shell options, and functions defined here do not modify your
# original Zsh environment.  The shell process running at this extra level of
# indirection ensures that cleanup tasks are executed no matter how the child
# task environment terminates.  The `spawn()` function makes the transition
# from this layer to the child layer.
#
# Examples of things that `setup()` can do:
# - mount volumes
# - create temporary working directories
# - populate files with relevant data
# - download files from the internet
#
# When `setup()` returns non-zero the task is aborted.
# `setup()` is optional.
#
#
# The `cleanup()` function can effectively undo the effects of `setup()`,
# ensuring that your return to the original grandparent process leaves you in
# an pristine state.
#
#
# The `spawn()` function is called exactly once, in the Parent shell, after
# `setup()` has succeeded and after `cleanup()` has been armed on the signals
# in CLEANUP_TRAPS.  Its job is to put the user in front of a child shell; the
# moment `spawn()` returns, the Parent regards the session as over and runs
# `cleanup()`.
#
# `spawn()` is optional.  When a task does not define it, __TASKS.zsh runs:
#
#     TASK=$TASKNAME $ZSH_NAME
#
# A few rocks to keep in mind:
#
# - The child must be told which task it belongs to.  Putting TASK=$TASKNAME
#   in its environment before zsh starts is what makes the child source the
#   task script a second time, which is what runs `env()`.  Start the child
#   any other way (`sudo --login $ZSH_NAME` on its own, say) and you get a
#   bare shell with no env(), no todo() and no help().
# - Whatever `spawn()` runs *is* the session.  A shell is customary but not
#   required: wrap it in `nice`, `ttyrec` or `script`, or run a single program
#   that exits when the user quits it.  Several tasks do exactly that.
# - A non-zero return from `spawn()` does not abort anything; `cleanup()` runs
#   either way.
# - Anything `spawn()` prints appears above the child's first prompt.
#
# When a task needs root to do its setup but must hand the user back their own
# uid, the conventional shape is:
#
#     setup()   { raisePrivs; ...root-only work... }
#     spawn()   { dropPrivsAndSpawn $ZSH_NAME }
#     cleanup() { ...root-only undo... }
#
# cleanup() runs in the Parent shell, which is still root - exactly what you
# want for the unmount.  See "Privileges" below before copying this shape.
#
# The `env()` function runs exactly once, in the Child shell, after that
# shell has chdir'd back to the directory the task was launched from and
# before the user is shown a prompt.  It is your last word on what the task
# environment looks like.
#
# Because `env()` runs in the interactive child:
#
# - Everything it defines (functions, aliases, variables, shell options, key
#   bindings, $PROMPT) lives and dies with the child.  The grandparent shell is
#   untouched, so be as rude as you like to $PATH and company.
# - None of it reaches `cleanup()`, which runs later in the Parent shell.
#   State that both the child and `cleanup()` need must be exported from
#   `setup()`; `env()` should present state, not create it.
# - The user is waiting to be prompted, so keep it quick.  Slow, failure-prone
#   work (downloading, compiling, mounting) belongs in `setup()`, where a
#   failure can still abort the task with `die`.
# - The framework helpers (`err`, `warn`, `die`, `echodo`, ...) are still
#   defined while `env()` runs, but they are unfunctioned after `env()` returns
#   unless the task names them in `_KEEP_FUNCTIONS`.
# - `env()` is your chance to talk to the user: a short usage message, or a
#   reminder of the next step, goes a long way.
#
# `env()` is optional too - without it the user simply lands in an ordinary
# shell, inside the environment `setup()` prepared.
#
# Examples of things that `env()` can do:
#
# - chdir into the directory the task is about
# - print explanatory messages and instructions for the user
# - define useful functions, and name them in `_HELP` so `help` lists them
# - define aliases, completions and key bindings
# - seed the `_TODO` array so the next step shows above every prompt
# - adjust $PROMPT/$RPROMPT so the task is unmistakable
# - exec a program when the environment exists only to host it

# Explore EXAMPLE.zsh to see the role each of these functions play.
#
# ============================================================================
# WHAT A TASK FILE LOOKS LIKE
# ============================================================================
#
# A task is a standalone zsh script: a little metadata, whichever of the four
# hooks it needs, and this line at the very bottom:
#
#     source $0:h/__TASKS.zsh
#
# In order:
#
#     #!/bin/env zsh
#
#     PURPOSE="What this task is for"       # shown by the usage message
#     VERSION="1.0"
#        DATE="Thu Dec 10 2026"
#      AUTHOR="Your Name <you@example.com>"
#
#     PROGNAME=$0                           # path to this script
#     TASKNAME=$0:t:r                       # its basename, without .zsh
#
#     # ...any of setup(), spawn(), env(), cleanup()...
#
#     source $0:h/__TASKS.zsh               # must be the last line
#
# PROGNAME and TASKNAME must be assigned at the top level of the script, not
# inside a function: raisePrivs needs PROGNAME in order to re-exec the script,
# and the default spawn needs TASKNAME to hand to the child.  The source line
# must come last because it is what runs the hooks.
#
# ============================================================================
# WRITING A TASK FROM SCRATCH
# ============================================================================
#
# Copy the block below into ~/.zsh/tasks/mytask.zsh, chmod +x it, and run
# `mytask`.  Delete the hooks you do not need - each of the four is optional.
# Nothing outside the file has to be edited: the .zshrc snippet quoted under
# TESTING A TASK finds the task by name.
#
#     #!/usr/bin/env zsh
#
#     PURPOSE="Scratch space for the widget rewrite"
#     VERSION="1.0"
#        DATE="Thu Dec 10 2026"
#      AUTHOR="Your Name <you@example.com>"
#
#     PROGNAME=$0             # raisePrivs re-execs this path
#     TASKNAME=$0:t:r         # spawn hands this to the child as $TASK
#
#     setup() {
#         # Parent, once, before the task shell exists
#         mkdir -p ~/scratch/widget
#     }
#
#     env() {
#         # Child, once, before the first prompt
#         cd ~/scratch/widget
#         _TODO=("read NOTES" "$ make" "paste the diff into the ticket")
#         print "'todo' shows where you are; 'help' lists the commands."
#     }
#
#     cleanup() {
#         # Parent, once, when the task shell exits
#         print "That took $(prettySeconds)."
#     }
#
#     source $0:h/__TASKS.zsh      # must be the last line
#
# Four things that bite when copying:
#
#   - the source line goes last, at column 0; everything above it is your task
#   - PROGNAME and TASKNAME belong at the top level, never inside a function
#   - the file's basename is the command you type, so avoid a name that is
#     already a command or an alias
#   - a task may be a symlink (220.zsh is one), so it can live in the project
#     it serves
#
# ============================================================================
# HOW THIS FILE DECIDES WHAT TO DO
# ============================================================================
#
# Four cases, tested in this order:
#
# 1. No arguments and no $TASK: the user launched the task.
#
#        setup()  ->  trap CLEANUP_TRAPS  ->  spawn()
#                                                 |  child shell exits
#                                                 v
#                                             cleanup()
#
#    A non-zero return from setup() aborts the task before anything is
#    spawned.  A missing spawn() means TASK=$TASKNAME $ZSH_NAME.  cleanup()
#    runs however the child leaves - normal exit, non-zero exit, or any signal
#    listed in CLEANUP_TRAPS.
#
# 2. Exactly one argument, equal to $TASK: the child shell is starting up, and
#    its .zshrc has re-sourced this script because $TASK was set.
#
#        cd back to $_KEEP_PWD  ->  env()
#        ->  todo() and help() wired up (if _TODO/_HELP were defined)
#        ->  framework helpers unfunctioned  ->  the user sees a prompt
#
# 3. Something else while $TASK is set: rejected.  Tasks do not nest - if a
#    task must launch another one, `unset TASK` around the call.
#
# 4. Anything else: print the usage message built from PURPOSE, VERSION, DATE
#    and AUTHOR, then exit 1.
#
# ============================================================================
# VARIABLES THE FRAMEWORK READS
# ============================================================================
#
#   PROGNAME           path to this script; needed by raisePrivs
#   TASKNAME           task name; handed to the child as $TASK
#   PURPOSE VERSION DATE AUTHOR
#                      metadata for the usage message (case 4)
#   CLEANUP_TRAPS      signals that trigger cleanup(); starts as (INT TERM).
#                      Add HUP when the terminal may be closed under you:
#                          CLEANUP_TRAPS+=(HUP)
#   _KEEP_FUNCTIONS    framework helpers to leave in the child shell; they are
#                      removed by default to keep the environment clean
#   _TODO              array; when it is set and non-empty the child gets
#                      todo() and the head of the list shows above each prompt
#   _HELP              associative array of FUNCTION -> DESCRIPTION; when it
#                      is set the child gets help() listing them
#   TASK               the child's marker, set by spawn(); also what stops a
#                      task from nesting.  Never repurpose it.
#   _KEEP_PWD          set by raisePrivs; the directory the child returns to
#   _TASK_UID          set by raisePrivs; the uid to drop back to
#
# ============================================================================
# HELPERS YOU MAY CALL
# ============================================================================
#
#   err MSG...          red "ERROR: MSG" on stderr
#   warn MSG...         yellow "WARNING: MSG" on stderr
#   die MSG...          err, then exit 1 (use it in setup/spawn/cleanup)
#   echodo CMD...       print the command, then run it; with $DRYRUN non-empty
#                       it only prints.  Use it for anything destructive.
#   pause               wait for the user to press [Enter]
#   prettySeconds [N]   format N (default $SECONDS) as [[Dd ]HH:]MM:SS
#   persistentTodo FILE back a _TODO list with FILE, saved on shell exit
#   raisePrivs          re-exec this script as root (see Privileges)
#   dropPrivsAndSpawn CMD...
#                       start CMD (default zsh) as the original user
#
# Each is defined only when the task has not already defined it, so a task may
# replace any of them.  They are available throughout setup(), spawn() and
# cleanup(); in the child they are removed once env() returns, unless named in
# _KEEP_FUNCTIONS.
#
# ============================================================================
# GUIDING THE USER: todo AND help
# ============================================================================
#
# A task is not a script that runs and exits; it hands the user a shell.  What
# the user is meant to do next belongs in the prompt, and that is what these
# two arrays are for.  Both are set inside env(), because the child re-reads
# the task only there.
#
# _TODO  is a plain array of steps.  If it is non-empty when env() returns:
#
#   - todo() joins precmd_functions, so every prompt is preceded by
#     "[TODO] <first item>"
#   - a shell function todo() is defined (unless the task already has one):
#
#       todo                   print the next task
#       todo list              print every task with its index
#       todo next              drop the first task, no questions asked
#       todo done [index]      drop the numbered task (no index means the first)
#       todo rm [index]        same as done
#       todo skip index        drop everything before `index`
#       todo it [args...]      run the first task if it begins with "$ "
#       todo add TASK          append to the list
#       todo clear             forget the whole list
#       todo help              show the above
#
# An item beginning with "$ " is a command, so the list can drive the task:
#
#   _TODO=(
#       "$ mkdir -p \$WORKDIR"
#       "$ cd \$WORKDIR"
#       "read the README"
#       "$ make"
#   )
#
# `todo it` evals that command with any extra arguments appended and drops the
# item only if the command succeeds: a failed step stays at the top of the list
# to be retried, and `todo it` returns its exit status.  An item whose text
# begins with a quote is not a command, which is how a step may mention a "$ "
# line without running it.  Because `todo next` and `todo done` do not check
# whether the work was done, prefer "$ ..." items with `todo it` when a step
# can fail, and plain text with `todo next` when it cannot.
#
# persistentTodo FILE, called from env(), swaps the inline list for one kept in
# a file: a readable FILE is split on newlines into _TODO, a missing one just
# starts the list empty, and storePersistentTodo() is defined and appended to
# zshexit_functions so the list is written back as the task's shell exits.  It
# also sets _TODO_PERSISTENT, which keeps todo() on offer while the list is
# still empty - the first run of a file-backed task is exactly when `todo add`
# is wanted.  chicken.zsh is the only user.
#
# _HELP is an associative array of FUNCTION -> DESCRIPTION.  If it is non-empty
# when env() returns, a help() function is defined that prints the task name
# underlined, then the pairs in two sorted, aligned columns.  It documents the
# functions the task defined, so the names must be the real ones:
#
#   typeset -gA _HELP
#   _HELP+=("build" "compile everything into \$PREFIX")
#   build() { ... }
#
# A function left out of _HELP is invisible to `help`, which is usually what
# internals deserve; a name in _HELP that no function answers to prints a line
# of help for something the user cannot run.
#
# Neither array survives the prompt-time cleanup below, but todo() and help()
# are defined before it runs, so they live on in the child.
#
# ============================================================================
# PRIVILEGES
# ============================================================================
#
# raisePrivs execs:
#
#     sudo --login _KEEP_PWD=$PWD _TASK_UID=$UID SHLVL=$SHLVL $PROGNAME
#
# Because it execs, it never returns: the script starts over from the top, this
# time as root, and this time raisePrivs finds $UID == 0 and does nothing.  So
# a setup() that raises privileges runs twice and must survive that - detect
# work already done and skip it or `die`, the way mntfloppy.zsh does.  --login
# hands root a root environment, so _KEEP_PWD carries the user's directory
# across and _TASK_UID remembers who to come back to.
#
# dropPrivsAndSpawn execs, as root:
#
#     sudo --login _KEEP_PWD=$_KEEP_PWD SHLVL=$SHLVL TASK=$TASKNAME \
#          -u \#$_TASK_UID $ZSH_NAME
#
# which is the way down: an ordinary shell, in the right directory, marked with
# TASK so that env() runs.  cleanup() then runs in the Parent shell, still as
# root - which is what you want for the unmount.
#
# ============================================================================
# WHEN YOU EDIT THIS FILE
# ============================================================================
#
# Every task in this directory inherits whatever this file says; a change here
# is a change to all of them.  In particular:
#
# - Leave PROGNAME/TASKNAME assignment, the four dispatch cases and the
#   unfunction list alone unless you know what depends on them.
# - A new helper gets an `if ! functions X` guard so tasks can override it, and
#   a place in the unfunction loop unless it must survive into the child.
# - Bump VERSION and DATE for behaviour, not for style.
#
# ============================================================================
# TESTING A TASK
# ============================================================================
#
#   $ zsh -n tasks/mytask.zsh         check syntax, run nothing
#   $ ( cd /tmp && tasks/mytask.zsh ) run it from an unrelated directory
#   $ DRYRUN=1 tasks/mytask.zsh       show what echodo() would do
#
# The child needs this snippet in .zshrc (the one this dotzsh ships), which is
# how env() ever gets called:
#
#     [[ -n "$TASK" && -x ~/.zsh/tasks/$TASK.zsh ]] \
#         && source ~/.zsh/tasks/$TASK.zsh $TASK \
#         || true   # never let zsh think .zshrc failed
#
# Without it, setup() and cleanup() still work but env() never runs: you land
# in an unadorned shell and the task merely looks broken.
#
# ============================================================================
# WHEN THINGS GO WRONG
# ============================================================================
#
# The task exits the instant it starts, printing a usage message.
#     One of PROGNAME/TASKNAME was empty or the task was passed an argument
#     other than its own name, so dispatch fell through to usage.  Look at the
#     top of the file.
#
# The task prints nothing and hands you straight back a shell.
#     setup() returned non-zero.  Run it as `zsh -x mytask.zsh` to see which
#     command decided that.
#
# You land in a plain shell: no todo list, no cd, no help().
#     env() never ran.  The child re-sources the task only if .zshrc carries
#     the snippet quoted above and the task is executable at the path it
#     names.  `print $TASK` in that shell: empty means the hook is missing, set
#     means env() failed partway.
#
# `help` does not list a function you defined.
#     _HELP must be declared with `typeset -gA _HELP` inside env(), and the key
#     must be spelled exactly like the function.  Leaving internals out of it
#     is intended.
#
# `todo` is missing, or `todo it` does nothing.
#     _TODO was empty when env() returned and the list is not file-backed.
#     `todo it` only runs items whose text begins with "$ ".
#
# "You can't recursively enter tasks!  This isn't like Inception!"
#     $TASK was already set: a task was started from inside a task shell.
#     Exit to a normal shell first.
#
# setup() ran twice.
#     raisePrivs execs the script, so the whole file starts over as root and
#     setup() runs a second time.  Make it idempotent - `mkdir -p`,
#     `mountpoint -q || mount`, `[[ -e $X ]] || ...`.  mntfloppy.zsh is the
#     worked example.
#
# cleanup() could not undo what setup() did.
#     It runs in the Parent, so it sees what setup() exported, not what env()
#     set.  Anything env() creates has to be exported from setup() (or written
#     to a file) to reach cleanup().
#
# The terminal is left in a strange state - no echo, a broken prompt.
#     A task that changes terminal modes or PROMPT has to restore them in
#     cleanup(); `stty sane` is the emergency exit.
#
# ============================================================================
# CHANGELOG
# ============================================================================
#
# Bump VERSION and DATE at the top of this file whenever the framework
# changes, and add the line here in the same commit.  For 1.14 and before,
# `git log -p tasks/__TASKS.zsh` has the detail.
#
#   1.25  Thu Dec 10 2026  persistentTodo() accepts a list file that does not
#                          exist yet and creates it on exit; a file-backed list
#                          keeps todo() even while it is empty (_TODO_PERSISTENT).
#                          Documentation completed; EXAMPLE.zsh's CLEANUP_TRAPS
#                          comment corrected to match the real default.
#   1.24  Thu Dec 10 2026  Documentation: spawn(), env(), task file layout,
#                          dispatch, variables read, helper functions, the
#                          todo()/help() layer, privileges, testing.
#   1.22  Thu Dec 10 2026  _KEEP_PWD restored with $SHUSH when the task's
#                          directory no longer exists.
#   1.21  Sun Dec  6 2026  echodo() prints "$*" again, quoting intact.
#   1.20  Tue Aug 18 2026  CLEANUP_TRAPS defaults to (INT TERM), so Ctrl-C runs
#                          cleanup().
#   1.19  Fri Nov 28 2025  warn()/die() rewritten around a new err(); $PWD is
#                          preserved through dropPrivsAndSpawn().
#   1.18  Tue May 27 2025  tasks raise privileges with `sudo --login`, shedding
#                          the caller's environment.
#   1.17  Sat Apr 19 2025  env var handling corrected across raisePrivs() and
#                          dropPrivsAndSpawn().
#   1.16  Tue Mar 11 2025  raisePrivs() exports HOME=/root.
#   1.15  Sun Oct  1 2023  cleanup() can run on a trapped signal
#                          (CLEANUP_TRAPS).
#
# If cleanup() is defined, run it upon Ctrl-C
CLEANUP_TRAPS=(INT TERM)

if ! functions raisePrivs >/dev/null; then
	raisePrivs() {
		if [[ -z "$PROGNAME" ]]; then
			warn "PROGNAME variable is not set in this task!"
			die  "Please put 'PROGNAME=\$0' near the top of this task"
		fi

		[[ $UID != '0' ]] && \
			exec sudo --login _KEEP_PWD=$PWD _TASK_UID=$UID SHLVL=$SHLVL $PROGNAME
	}
fi

if ! functions dropPrivsAndSpawn >/dev/null; then
	dropPrivsAndSpawn() {
		if [[ $UID == '0' ]]; then
			sudo --login _KEEP_PWD=$_KEEP_PWD SHLVL=$SHLVL TASK=$TASKNAME -u \#$_TASK_UID ${@:-$ZSH_NAME}
		else
			TASK=$TASKNAME ${@:-$ZSH_NAME}
		fi
	}
fi


#
# Print colorized and annotated error/warning messages to STDERR
if ! functions err >/dev/null; then
	err() {
		print -Pu2 "%B%F{red}ERROR: $@%f%b"
	}
fi


if ! functions warn >/dev/null; then
	warn() {
		print -Pu2 "%B%F{yellow}WARNING: $@%f%b"
	}
fi


#
# Emit an error message to STDERR and exit with failure
if ! functions die >/dev/null; then
	die() {
		err "$@"
		exit 1
	}
fi


#
# Show a command and then run it
# When the environment variable DRYRUN is non-empty, do not
# actually make any changes, but only show what would be done
if ! functions echodo >/dev/null; then
	echodo() {
		print "$*"
		[[ -z $DRYRUN ]] && "$@" || true
	}
fi


#
# Wait for user to press [Enter]
if ! functions pause >/dev/null; then
	pause() { read "?Press [Enter] to continue "; }
fi

if ! functions prettySeconds >/dev/null; then
	prettySeconds() {
		local -i seconds=${1:-$SECONDS}
		local -a result

		for factor in 60 60 24; do
			(( seconds == 0 )) && break
			result=($(( seconds % factor )) ${result[@]})
			seconds=$(( seconds / factor ))
		done
		(( seconds != 0 )) && result=($seconds ${result[@]})

		case ${#result[@]} in
			4) printf '%dd %02d:%02d:%02d' ${result[@]} ;;
			3) printf '%02d:%02d:%02d' ${result[@]} ;;
			2) printf '%02d:%02d' ${result[@]} ;;
			1) printf '00:%02d' ${result[@]} ;;
		esac
	}
fi


if ! functions persistentTodo >/dev/null; then
	persistentTodo() {
		if [[ -z $1 ]]; then
			print "Usage: persistentTodo(TODOLIST)" 1>&2
			return 1
		fi

		typeset -g -a _TODO
		# marks the list as file-backed, so todo() exists even before the
		# first item has been added
		typeset -g _TODO_PERSISTENT=1

		# A missing file is normal: the list starts empty and the zshexit
		# hook creates the file the first time it has something to write.
		if [[ -e $1 && ! -r $1 ]]; then
			err "persistentTodo(): cannot read file '$1'"
			return 1
		fi

		if ! zmodload zsh/mapfile 2>/dev/null; then
			err "persistentTodo(): zsh/mapfile is unavailable"
			return 1
		fi

		[[ -s $1 ]] && _TODO=( ${(f)mapfile[$1]} )

		eval "storePersistentTodo() {; [[ 0 == \$#_TODO ]] || print \${(F)_TODO} > $1; }"
		declare -a -g zshexit_functions
		zshexit_functions+=storePersistentTodo
	}
fi


#
# Commands to execute when this script is run by the user
if [[ 0 == "$#" && -z "$TASK" ]]; then
	if functions setup >/dev/null; then setup || exit $?; fi

	if functions cleanup >/dev/null && [[ -n $CLEANUP_TRAPS ]]; then
		trap cleanup ${CLEANUP_TRAPS[@]}
	fi

	if functions spawn >/dev/null; then
		spawn
	else
		TASK=$TASKNAME $ZSH_NAME
	fi

	if functions cleanup >/dev/null; then cleanup; fi

	#
	# Commands to run when this script is sourced above
	# (I can tell I'm being sourced only because $TASK is defined)
elif [[ 1 == "$#" && "$TASK" == "$1" ]]; then

	# check whether we need to chdir into the grandparent's PWD
	[[ -d $_KEEP_PWD ]] && SHUSH=1 cd $_KEEP_PWD

	if functions env >/dev/null; then env; fi

	# If a _TODO array was defined in the user's env() function, set up some
	# fun todolist helpers...  persistentTodo() also sets _TODO_PERSISTENT, so
	# that a file-backed list still offers todo() on the day it is empty
	if [[ $parameters[_TODO] =~ 'array' && 0 != $#_TODO ]] || [[ -n $_TODO_PERSISTENT ]]; then
		# Remind of the next task with each prompt
		[[ 0 == ${+precmd_functions} || 0 == $precmd_functions[(I)todo] ]] \
			&& precmd_functions+=(todo)

		#
		# Define a todo() shell function that rocks
		if ! functions todo >/dev/null; then
			todo() {
				case $1 in
					'') #no extra args, show the next task
						[[ 0 != $#_TODO ]] && print "\n[TODO] $_TODO[1]" ;;

					list) # pretty print the list
						i=0
						width=$#_TODO; width=$#width #poor man's log()
						for T in $_TODO; do
							let i++
							printf "%*d. %s\n" $width $i $T
						done ;;

					rm|next|done) # complete an arbitrary task
						if [[ -z $2 ]]; then
							[[ 0 != $#_TODO ]] && shift _TODO
						elif [[ $2 -le $#_TODO ]]; then
							print "Completed '$_TODO[$2]'"
							_TODO[$2]=()
						fi
						[[ 0 == $#_TODO ]] && print "All done!" || true ;;

					skip)
						if [[ -z $2 ]]; then
							print "todo skip: Specify a task to skip to"
						elif (( $2 < 1 )) || (( $2 > ${#_TODO[@]} )); then
							print "todo skip: Task $2 is out of bounds"
						else
							for ((I=1; I<$2; I++)) _TODO[1]=()
						fi
						;;

					it) # if next task begins with '$', run it as a shell cmd
						# any extra arguments are forwarded on to the command
						if [[ 0 != $#_TODO && ${_TODO[1]#$ } != $_TODO[1] ]]; then
							local cmd=${_TODO[1]#$ }
							eval "${=~cmd} $argv[2,$#argv]"
							local ret=$?
							if [[ 0 == $ret ]]; then
								_TODO[1]=()
								[[ 0 == $#_TODO ]] && print "All done!" || true
							else
								return $ret
							fi
						fi
						;;

					add)  # add a new task to the end of the list
						[[ -n $2 ]] && _TODO+=$argv[2,-1] ;;

					clear) # delete the entire TODO list
						unset _TODO ;;

					help)
						>&1 <<-'HELP'
						todo                   Print the next task
						todo list              List each task with its index
						todo next              Remove the current task
						todo skip index        Skip ahead to the specified task
						todo rm|done [index]   Remove the current (or numbered) task from the list
						todo add TASK          Append TASK to list (quote it!)
						todo clear             Delete the entire list
						todo it [args]         Execute the next task if begins with '$', with any args
						todo help              Show this message
						HELP
						;;
				esac
			}
		fi
	fi

	#
	# If a _HELP associative array was defined in the user's env() function,
	# enable the help function
	if [[ ($parameters[_HELP] =~ 'association') || 0 -lt $#_HELP ]]; then
		if ! functions help >/dev/null; then
			help() {
				print $TASKNAME task help
				print ${(r:${#TASKNAME}::=:)}==========
				print -aC 2 ${(kva)_HELP} | sort
				print
			}
		fi
	fi

	#clean up the environment
	for F in setup spawn cleanup env prettySeconds persistentTodo \
		pause warn err die raisePrivs dropPrivsAndSpawn echodo; do
		[[ -z "$_KEEP_FUNCTIONS[(r)$F]" ]] && unfunction $F 2>/dev/null
	done
	unset _KEEP_FUNCTIONS

	#
	# Do not allow tasks to be recursively entered
elif [[ -n "$TASK" ]]; then
	>&1 <<-NORECURSION
	$TASKNAME error:
	You can't recursively enter tasks!  This isn't like Inception!

	NORECURSION

	exit 2

	#
	# Usage information, such as it is...
else
	>&1 <<-USAGE
	$TASKNAME v$VERSION
	$DATE
	by $AUTHOR

	$PURPOSE

	Usage:
	$TASKNAME.zsh (no arguments allowed)

	This script sets up a custom environment and launches a child zsh within it.
	When the child zsh exits, your previous environment is restored.  In order
	for this to work, the child zsh process needs to run the following
	instructions on startup:

	[[ -n "\$TASK" && -x $0:a:h/\$TASK.zsh ]] \\
	    && source $0:a:h/\$TASK.zsh \$TASK \\
	    || true  # don't let zsh think that your .zshrc failed!

	Be sure to add this snippet to the end of your .zshrc; when it is not present
	the env() function will not be executed.  While you are within this task, the
	TASK environment variable will be populated with this task's name.

	USAGE

	exit 1
fi

# vim:set foldenable foldmethod=indent filetype=sh tabstop=4 noexpandtab:
