// Chronicle Two for the PlayStation 5 - libc functions Rust's FreeBSD std imports but the
// console's libraries do not export, linked into the title (ps5/cmake/ps5-game.cmake).
//
// From rlx-ps5's compat/compat.c (MIT-RLX/rlx 326e3e4):
// Copyright (C) 2026 Eugene Hauptmann, Nataliya Kosmyna.
// SPDX-License-Identifier: MIT OR Apache-2.0
//
// Changed for a title: dl_iterate_phdr is ps5/src/shims.c's (bound by link-title.sh), and the
// FreeBSD 12 stat/dirent wrappers are not `ld --wrap`s, which would also redirect the C++ code's
// calls (FreeBSD 11 layouts) and overrun its buffers. link-title.sh renames stat, lstat, fstat,
// fstatat and readdir to ps5rs_<name> inside the Rust archive alone (llvm-objcopy --redefine-sym).

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <pthread_np.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

// std names its threads with the POSIX-2008 call; Sony's libkernel only has
// FreeBSD's original `pthread_set_name_np`.
int pthread_setname_np(pthread_t thread, const char *name) {
    pthread_set_name_np(thread, name);
    return 0;
}

// std's `TcpListener::accept` calls `accept4(..., SOCK_CLOEXEC)`. The SDK's
// headers declare it (FreeBSD 10+), but libkernel only exports `accept`.
int accept4(int fd, struct sockaddr *addr, socklen_t *len, int flags) {
    int c = accept(fd, addr, len);
    if (c < 0) {
        return c;
    }
    if (((flags & SOCK_CLOEXEC) && fcntl(c, F_SETFD, FD_CLOEXEC) < 0) ||
        ((flags & SOCK_NONBLOCK) && fcntl(c, F_SETFL, fcntl(c, F_GETFL) | O_NONBLOCK) < 0)) {
        close(c);
        return -1;
    }
    return c;
}

// ── FreeBSD 11 → 12 `stat` / `dirent` ──────────────────────────────────────
//
// The console's libc is FreeBSD 11 (32-bit ino_t, 16-bit nlink_t). Rust's std
// only builds against the libc crate's FreeBSD 12 layouts (64-bit inodes), so
// its calls are renamed to these in the Rust archive (see the top): each one
// calls Sony's function with the FreeBSD 11 struct and widens the result into
// the caller's FreeBSD 12 one. Layouts mirror libc's `freebsd12` module.

struct stat12 {
    uint64_t st_dev;
    uint64_t st_ino;
    uint64_t st_nlink;
    uint16_t st_mode;
    int16_t st_padding0;
    uint32_t st_uid;
    uint32_t st_gid;
    int32_t st_padding1;
    uint64_t st_rdev;
    struct timespec st_atim;
    struct timespec st_mtim;
    struct timespec st_ctim;
    struct timespec st_birthtim;
    int64_t st_size;
    int64_t st_blocks;
    int32_t st_blksize;
    uint32_t st_flags;
    uint64_t st_gen;
    uint64_t st_spare[10];
};
_Static_assert(sizeof(struct stat12) == 224, "FreeBSD 12 struct stat is 224 bytes");

struct dirent12 {
    uint64_t d_fileno;
    int64_t d_off;
    uint16_t d_reclen;
    uint8_t d_type;
    uint8_t d_pad0;
    uint16_t d_namlen;
    uint16_t d_pad1;
    char d_name[256];
};

static void widen_stat(const struct stat *s, struct stat12 *o) {
    memset(o, 0, sizeof(*o));
    o->st_dev = s->st_dev;
    o->st_ino = s->st_ino;
    o->st_nlink = s->st_nlink;
    o->st_mode = s->st_mode;
    o->st_uid = s->st_uid;
    o->st_gid = s->st_gid;
    o->st_rdev = s->st_rdev;
    o->st_atim = s->st_atim;
    o->st_mtim = s->st_mtim;
    o->st_ctim = s->st_ctim;
    o->st_birthtim = s->st_birthtim;
    o->st_size = s->st_size;
    o->st_blocks = s->st_blocks;
    o->st_blksize = s->st_blksize;
    o->st_flags = s->st_flags;
    o->st_gen = s->st_gen;
}

#define WIDEN_CALL(call)            \
    struct stat s;                  \
    int r = (call);                 \
    if (r == 0) widen_stat(&s, out); \
    return r;

int ps5rs_stat(const char *path, struct stat12 *out) { WIDEN_CALL(stat(path, &s)) }
int ps5rs_lstat(const char *path, struct stat12 *out) { WIDEN_CALL(lstat(path, &s)) }
int ps5rs_fstat(int fd, struct stat12 *out) { WIDEN_CALL(fstat(fd, &s)) }
int ps5rs_fstatat(int fd, const char *path, struct stat12 *out, int flag) {
    WIDEN_CALL(fstatat(fd, path, &s, flag))
}

// One entry per thread: std copies the name out before its next readdir call.
struct dirent12 *ps5rs_readdir(DIR *dir) {
    static __thread struct dirent12 out;
    struct dirent *d = readdir(dir);
    if (d == NULL) {
        return NULL;
    }
    memset(&out, 0, offsetof(struct dirent12, d_name));
    out.d_fileno = d->d_fileno;
    out.d_reclen = sizeof(out);
    out.d_type = d->d_type;
    out.d_namlen = d->d_namlen;
    memcpy(out.d_name, d->d_name, d->d_namlen);
    out.d_name[d->d_namlen] = '\0';
    return &out;
}

// ── Processes, pipes and peers ─────────────────────────────────────────────
//
// Calls std makes for Command, UnixStream::peer_cred and fs::mkfifo, which kazarov_core never
// uses on the console. No Sony library has them; each fails as the console would.

int getpeereid(int fd, uid_t *uid, gid_t *gid) {
    (void)fd, (void)uid, (void)gid;
    errno = ENOSYS;
    return -1;
}

int killpg(pid_t group, int signal) {
    (void)group, (void)signal;
    errno = ENOSYS;
    return -1;
}

int mkfifo(const char *path, mode_t mode) {
    (void)path, (void)mode;
    errno = ENOSYS;
    return -1;
}

int pipe2(int fds[2], int flags) {
    (void)fds, (void)flags;
    errno = ENOSYS;
    return -1;
}

int setgid(gid_t gid) {
    (void)gid;
    errno = ENOSYS;
    return -1;
}

// Weak in std (Command::current_dir), but ps5-native-tool takes no import that no stub defines
int posix_spawn_file_actions_addchdir(void *actions, const char *path) {
    (void)actions, (void)path;
    return ENOSYS;
}

int posix_spawn_file_actions_addchdir_np(void *actions, const char *path) {
    (void)actions, (void)path;
    return ENOSYS;
}
