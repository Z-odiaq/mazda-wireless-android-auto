// Music jitter buffer for the Mazda headunit app (LD_PRELOAD).
// Music (48 kHz stereo) goes into a ring and a separate thread plays it, so a late
// Wi-Fi packet does not become a gap. Voice (mono) passes straight through.
// Also makes the phone connection survive short Wi-Fi stalls, notices a dropped phone,
// and stops the app from freezing when it reconnects.
typedef unsigned int u32; typedef unsigned char u8;
typedef struct snd_pcm snd_pcm_t;
typedef unsigned long pthread_t; struct ts { long s, ns; };
extern void *dlsym(void *, const char *);
extern int pthread_create(pthread_t *, const void *, void *(*)(void *), void *);
extern int pthread_join(pthread_t, void **);
extern int usleep(unsigned), clock_gettime(int, struct ts *);
extern int open(const char *, int, ...), close(int), rename(const char *, const char *);
extern int snprintf(char *, __SIZE_TYPE__, const char *, ...);
extern long write(int, const void *, __SIZE_TYPE__);
extern void *memcpy(void *, const void *, __SIZE_TYPE__);

extern int setsockopt(int, int, int, const void *, u32);
extern int *__errno_location(void);

#define TEXT_LO 0x17e000ul      // code range of the headunit program itself
#define TEXT_HI 0x505590ul
#define PHONE_WAIT 10000u       // give a stalled phone 10 s before giving up
#ifdef HOST_TEST
#define FROM_APP() 1
#else
#define FROM_APP() ((unsigned long)__builtin_return_address(0) - TEXT_LO < TEXT_HI - TEXT_LO)
#endif

#define RING 524288u            // 2.7 s, power of two
#define PRE  (36000u * 4u)      // start playing at 750 ms
#define HIGH (84000u * 4u)      // more than 1.75 s waiting means we are running late
#define CHUNK (1024u * 4u)      // 21 ms
#define STAT "/tmp/aa-audio.stat"

static u8 ring[RING];
static u32 head, tail, last_ms;  // head: written by app, tail: read by player
static u32 gaps, max_late, min_fill = RING, full_waits, errors, xruns, dropped, skips;
static u32 stalls, max_stall, frames, max_frame_gap, last_frame, links;
static int phone = -1;
static int run; static pthread_t th; static snd_pcm_t *mus;
static long (*r_writei)(snd_pcm_t *, const void *, unsigned long);
static int (*r_recover)(snd_pcm_t *, int, int), (*r_close)(snd_pcm_t *);
static long (*r_f2b)(snd_pcm_t *, long);

#define LD(x) __atomic_load_n(&(x), __ATOMIC_ACQUIRE)
#define ST(x, v) __atomic_store_n(&(x), (v), __ATOMIC_RELEASE)

static u32 now(void) { struct ts t; clock_gettime(1, &t); return (u32)t.s * 1000u + (u32)t.ns / 1000000u; }

static void init(void) {
    if (r_writei) return;
    r_recover = dlsym((void *)-1, "snd_pcm_recover");
    r_close = dlsym((void *)-1, "snd_pcm_close");
    r_f2b = dlsym((void *)-1, "snd_pcm_frames_to_bytes");
    r_writei = dlsym((void *)-1, "snd_pcm_writei");
}

static void stat_out(int playing) {
    char b[360];
    int n = snprintf(b, sizeof b, "playing=%d buffered_ms=%u lowest_ms=%u gaps=%u longest_wait_ms=%u full_waits=%u errors=%u xruns=%u dropped=%u stalls=%u longest_stall_ms=%u frames=%u longest_frame_gap_ms=%u links=%u skips=%u\n",
        playing, (LD(head) - LD(tail)) / 192u, min_fill == RING ? 0 : min_fill / 192u, gaps, max_late, full_waits, errors, xruns, dropped,
        stalls, max_stall, frames, max_frame_gap, links, skips);
    int f = open(STAT ".new", 01 | 0100 | 01000, 0644);
    if (f < 0) return;
    write(f, b, n); close(f); rename(STAT ".new", STAT);
    min_fill = RING; max_late = 0; max_frame_gap = 0; max_stall = 0;
}

static void *player(void *a) {
    int playing = 0; u32 dry = 0, next = now() + 2000; (void)a;
    while (LD(run)) {
        u32 t = now(), fill = LD(head) - tail;
        if ((int)(t - next) >= 0) { stat_out(playing); next = t + 2000; }
        if (!playing) {
            // Full enough, or a short sound that has already ended.
            if (fill >= PRE || (fill && t - LD(last_ms) > 400)) { playing = 1; dry = 0; }
            else { usleep(10000); continue; }
        }
        // After a stall the phone sends everything at once. Everything, picture included, would
        // then stay late for good, so jump ahead once instead.
        if (fill > HIGH) { ST(tail, tail + ((fill - PRE) & ~3u)); skips++; continue; }
        if (fill < min_fill) min_fill = fill;
        if (!fill) {
            if (!dry) dry = t | 1;
            // The sound card still holds about 128 ms; after that it is a real gap or a pause.
            if (t - dry > 110) { playing = 0; gaps++; }
            else usleep(5000);
            continue;
        }
        dry = 0;
        u32 o = tail & (RING - 1), n = fill < CHUNK ? fill : CHUNK;
        if (n > RING - o) n = RING - o;
        long w = r_writei(mus, ring + o, n / 4);
        if (w < 0) {
            if (w == -32) xruns++; else errors++;
            if (r_recover(mus, (int)w, 1) < 0) usleep(20000);
            continue;
        }
        ST(tail, tail + (u32)w * 4);
    }
    return 0;
}

long snd_pcm_writei(snd_pcm_t *p, const void *buf, unsigned long frames) {
    init();
    if (r_f2b(p, 1) != 4) return r_writei(p, buf, frames);
    if (mus && mus != p) return r_writei(p, buf, frames);
    if (!mus) {
        head = tail = 0; last_ms = now(); mus = p; ST(run, 1);
        if (pthread_create(&th, 0, player, 0)) { run = 0; mus = 0; return r_writei(p, buf, frames); }
    }
    static int blocked;
    u32 waited = 0;
    const u8 *s = buf; u32 left = (u32)frames * 4, t = now(), late = t - last_ms;
    if (late > max_late) max_late = late;
    while (left) {
        u32 room = RING - (head - LD(tail));
        if (!room) {
            // Never hold up the connection for long: if the sound card is not taking
            // music (a phone call, for example), throw it away instead.
            if (blocked || waited >= 200) { blocked = 1; dropped++; break; }
            full_waits++; usleep(10000); waited += 10; continue;
        }
        blocked = 0;
        u32 o = head & (RING - 1), n = left < room ? left : room;
        if (n > RING - o) n = RING - o;
        memcpy(ring + o, s, n); ST(head, head + n); s += n; left -= n;
    }
    ST(last_ms, now());
    return (long)frames;
}

int snd_pcm_close(snd_pcm_t *p) {
    init();
    if (p && p == mus) { ST(run, 0); pthread_join(th, 0); mus = 0; }
    return r_close(p);
}

// ---- phone connection ----
static int (*r_connect)(int, const void *, u32), (*r_close_fd)(int);
static int (*r_select)(int, void *, void *, void *, void *);
static long (*r_read)(int, void *, __SIZE_TYPE__);
static int (*r_bcast)(void *), (*r_twait)(void *, void *, const struct ts *);
static int (*r_push)(void *, void *);
static void *quit_cond;
#define REAL(f, n) do { if (!f) f = dlsym((void *)-1, n); } while (0)

int connect(int fd, const void *a, u32 len) {
    REAL(r_connect, "connect");
    int r = r_connect(fd, a, len);
    const u8 *p = a;
    if (!r && len >= 8 && p[0] == 2 && p[2] == (5277 >> 8) && p[3] == (5277 & 255)) {
        int on = 1, idle = 10, every = 5, tries = 3;
        setsockopt(fd, 1, 9, &on, 4);       // SO_KEEPALIVE
        setsockopt(fd, 6, 4, &idle, 4); setsockopt(fd, 6, 5, &every, 4); setsockopt(fd, 6, 6, &tries, 4);
        ST(quit_cond, 0); ST(phone, fd); links++;
    }
    return r;
}

int close(int fd) {
    REAL(r_close_fd, "close");
    if (fd >= 0 && fd == LD(phone)) ST(phone, -1);
    return r_close_fd(fd);
}

// Waits for data from the phone. Returns select()'s result.
static int wait_phone(int fd, u32 ms) {
    unsigned long set[1024 / (8 * sizeof(long))];
    u32 t0 = now(), el = 0; int r = 0;
    REAL(r_select, "select");
    while (el < ms) {
        for (u32 i = 0; i < sizeof set / sizeof *set; i++) set[i] = 0;
        set[fd / (8 * sizeof(long))] = 1ul << (fd % (8 * sizeof(long)));
        struct { long s, us; } tv = { 0, 500000 };
        r = r_select(fd + 1, set, 0, 0, &tv);
        el = now() - t0;
        if (r > 0) break;
        if (r < 0 && *__errno_location() != 4) return r;
    }
    if (el > 400) { stalls++; if (el > max_stall) max_stall = el; }
    return r;
}

int select(int n, void *rd, void *wr, void *ex, void *tv) {
    REAL(r_select, "select");
    int fd = LD(phone);
    if (fd < 0 || !rd || wr || ex || !tv || n != fd + 1 || !FROM_APP()) return r_select(n, rd, wr, ex, tv);
    unsigned long *s = rd, bit = 1ul << (fd % (8 * sizeof(long)));
    if (!(s[fd / (8 * sizeof(long))] & bit)) return r_select(n, rd, wr, ex, tv);
    int r = wait_phone(fd, PHONE_WAIT);
    if (r <= 0) s[fd / (8 * sizeof(long))] &= ~bit;
    return r;
}

// The app treats a partly received message as a broken connection, so always fill the request.
long read(int fd, void *buf, __SIZE_TYPE__ len) {
    REAL(r_read, "read");
    if (fd < 0 || fd != LD(phone) || !FROM_APP()) return r_read(fd, buf, len);
    __SIZE_TYPE__ got = 0;
    while (got < len) {
        if (got && wait_phone(fd, PHONE_WAIT) <= 0) return -1;
        long r = r_read(fd, (u8 *)buf + got, len - got);
        if (r > 0) { got += r; continue; }
        if (r < 0 && *__errno_location() == 4) continue;
        *__errno_location() = 104;          // phone closed the connection
        return -1;
    }
    return (long)got;
}

// The app wakes its helper threads once when it reconnects. A thread that is busy at that
// moment misses it and the app then waits for that thread forever, so remember the wake-up.
int pthread_cond_broadcast(void *c) {
    REAL(r_bcast, "pthread_cond_broadcast");
    if (FROM_APP()) ST(quit_cond, c);
    return r_bcast(c);
}

int pthread_cond_timedwait(void *c, void *m, const struct ts *t) {
    REAL(r_twait, "pthread_cond_timedwait");
    if (c == LD(quit_cond) && FROM_APP()) return 0;
    return r_twait(c, m, t);
}

int gst_app_src_push_buffer(void *src, void *b) {
    REAL(r_push, "gst_app_src_push_buffer");
    u32 t = now(), g = t - last_frame;
    if (last_frame && g > max_frame_gap) max_frame_gap = g;
    last_frame = t; frames++;
    return r_push(src, b);
}

// The app flushes all disks each time its picture opens, which freezes sound on this car.
void sync(void) {
    static void (*r_sync)(void);
    REAL(r_sync, "sync");
    if (!FROM_APP()) r_sync();
}
