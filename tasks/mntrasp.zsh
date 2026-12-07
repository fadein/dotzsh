#!/bin/env zsh

PURPOSE="Mount/unmount /mnt/rasp"
VERSION="1.5"
   DATE="Sun Dec  6 2026"
 AUTHOR="Erik Falor <ewfalor@gmail.com>"
PROGNAME=$0
TASKNAME=$0:t:r

MOUNT=/bin/mount
UMOUNT=/bin/umount
MOUNT_POINT=/mnt/rasp
MOUNT_OPTS=(-o nolock)

setup() {
    logger mntrasp setup $MOUNT_POINT
    if $MOUNT | grep -q $MOUNT_POINT; then
        die "$MOUNT_POINT is already mounted"
    fi
    raisePrivs
    echodo $MOUNT $MOUNT_OPTS $MOUNT_POINT
    CLEANUP_TRAPS+=(HUP)
}

spawn() {
    dropPrivsAndSpawn $ZSH_NAME
}

cleanup() {
    logger mntrasp cleanup $MOUNT_POINT
    if $MOUNT | grep -q $MOUNT_POINT; then
        echodo $UMOUNT --force $MOUNT_POINT
    else
        warn "$MOUNT_POINT was already unmounted"
    fi
}

source $0:h/__TASKS.zsh

# vim:set foldenable foldmethod=indent filetype=sh tabstop=4 expandtab:
