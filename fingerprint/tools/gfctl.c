// gfctl: talk to the Goodix fingerprint TA (goodixfp) from Linux.
// Replays the start of libgf_hal's HalContext::init and dumps every reply.
// See ~/fp-re/NOTES.md for where each layout comes from.
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <time.h>
#include <sys/ioctl.h>
#include <sys/random.h>
#include <poll.h>
#include "tests_private.h"
#include <qcomtee_object_types.h>

#define TEE_FP_DEV "/dev/tee_fp"
#define TOUCH_DEV "/dev/input/event2"   /* Goodix Berlin capacitive touchscreen */
/* touchscreen reports at 16x the panel resolution (17856/1116 = 39680/2480). */
#define TOUCH_SCALE 16
#define SETTLE_MAJOR 12   /* contact size (panel px) of a firmly pressed fingertip */
/* Under-display sensor, panel pixels (ro.vendor.feature.fingerprint_sensorui_position_*).
 * Measured 2026-12-23 with "scan": the light reaches the sensor at exactly this point. */
#define SENSOR_CX_DEF 558
#define SENSOR_CY_DEF 1858
#define SENSOR_R  94
/* A finger is bigger than the sensor and the touchscreen reports the centroid of the
 * contact, which lands ~100 px off the disc centre even with the disc covered
 * (measured 2026-12-14: mean offset +85,+57). Accept touches this close. */
#define SENSOR_GATE_R 200
#define FP_IOC_RESET     0x6702
#define FP_IOC_POWER_ON  0x6707
#define FP_IOC_POWER_OFF 0x6708
#define FP_IOC_STATUS    0x80184700

#define T_CORE 1000
#define T_ALGO 1001
#define T_SENSOR 1002
#define T_DUMP 1004
#define T_SYNC 1012

#define PAYLOAD_SIZE (2u << 20)

static struct qcomtee_object *root, *env, *loader, *app, *payload;
static uint32_t token;
static int fpfd = -1;
static const char *persist_root = "/home/ander/fp-re/persist";
static const char *data_root = "/home/ander/fp-re/data";

/* On-screen status for the person pressing (read by fp-circle/shell.qml from /run/gf-status). */
static int g_inc = -1, g_ov = -1, g_q = -1, g_logo, g_rpc = -1, g_raw = -1;
static char g_msg[96] = "";
static void write_status(int remaining)
{
	static const char *last_hints[] = {
		"Desplaza el dedo 5 mm a la IZQUIERDA del circulo",
		"Desplaza el dedo 5 mm a la DERECHA del circulo",
		"Apoya solo la PUNTA (dedo casi vertical)",
		"Apoya la BASE (dedo muy tumbado)",
		"Gira la yema hacia la izquierda",
		"Gira la yema hacia la derecha" };
	static int nhint;
	const char *hint = remaining >= 0 && remaining <= 1 ? last_hints[(nhint++ / 3) % 6] :
			   remaining > 12 ? "Centro de la yema" :
			   remaining > 4 ? "Inclina hacia los lados y la base" :
					   "Punta y bordes de la yema";
	FILE *f = fopen("/run/gf-status.tmp", "w");
	if (!f) return;
	fprintf(f, "Quedan %d\n%s\n%s\n", remaining < 0 ? 20 : remaining, g_msg, hint);
	fclose(f);
	rename("/run/gf-status.tmp", "/run/gf-status");
}

static void hexdump(const void *p, size_t n)
{
	const uint8_t *b = p;
	for (size_t i = 0; i < n; i += 16) {
		size_t j, k = n - i < 16 ? n - i : 16;
		int zero = 1;
		for (j = 0; j < k; j++)
			if (b[i + j]) zero = 0;
		if (zero && i && i + 16 < n) continue;
		printf("      %04zx:", i);
		for (j = 0; j < k; j++) printf(" %02x", b[i + j]);
		printf("  ");
		for (j = 0; j < k; j++)
			putchar(b[i + j] >= 32 && b[i + j] < 127 ? b[i + j] : '.');
		putchar('\n');
	}
}

static uint64_t now_ms(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_REALTIME, &ts);
	return (uint64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static int fp_ioctl(unsigned long req, const char *what)
{
	int r = ioctl(fpfd, req, 0);
	printf("  tee_fp %s -> %d%s%s\n", what, r, r ? " " : "",
	       r ? strerror(errno) : "");
	return r;
}

static void fp_status(void)
{
	uint32_t st[6] = { 0 };
	if (ioctl(fpfd, FP_IOC_STATUS, st) == 0)
		printf("  tee_fp status: ver=%u powered=%u %u %u irq_gpio=%u %u\n",
		       st[0], st[1], st[2], st[3], st[4], st[5]);
}

/* IQSEEComCompat::sendRequest with the command payload in a memory object
 * whose address QTEE patches at offset 0 of the 64-byte request header. */
static int send_cmd(void *cmd, uint32_t len, uint32_t *ta_status)
{
	uint8_t req[64] = { 0 }, rsp[64] = { 0 }, req_out[64], rsp_out[64];
	uint32_t offs[4] = { 0, 0, 0, 0 }, is64 = 1;
	struct qcomtee_param p[10];
	qcomtee_result_t res;
	uint64_t ms = now_ms() / 1000 * 1000;

	static int talog = -1;
	uint8_t *pl = qcomtee_memory_object_addr(payload);
	if (talog < 0) talog = getenv("GF_TALOG") ? atoi(getenv("GF_TALOG")) : 0;
	if (len + 0x8000 > PAYLOAD_SIZE) return -1;
	memcpy(pl, cmd, len);
	memset(pl + len, 0, 0x8000);
	*(uint32_t *)(req + 24) = talog;
	*(uint32_t *)(req + 8) = len;
	*(uint32_t *)(req + 12) = ++token;
	memcpy(req + 16, &ms, 8);

	p[0].attr = QCOMTEE_UBUF_INPUT;  p[0].ubuf.addr = req;  p[0].ubuf.size = 64;
	p[1].attr = QCOMTEE_UBUF_INPUT;  p[1].ubuf.addr = rsp;  p[1].ubuf.size = 64;
	p[2].attr = QCOMTEE_UBUF_INPUT;  p[2].ubuf.addr = offs; p[2].ubuf.size = 16;
	p[3].attr = QCOMTEE_UBUF_INPUT;  p[3].ubuf.addr = &is64; p[3].ubuf.size = 4;
	p[4].attr = QCOMTEE_UBUF_OUTPUT; p[4].ubuf.addr = req_out; p[4].ubuf.size = 64;
	p[5].attr = QCOMTEE_UBUF_OUTPUT; p[5].ubuf.addr = rsp_out; p[5].ubuf.size = 64;
	p[6].attr = QCOMTEE_OBJREF_INPUT; p[6].object = payload;
	for (int i = 7; i < 10; i++) {
		p[i].attr = QCOMTEE_OBJREF_INPUT;
		p[i].object = QCOMTEE_OBJECT_NULL;
	}
	if (qcomtee_object_invoke(app, 0, p, 10, &res)) {
		printf("  sendRequest: transport error\n");
		return -1;
	}
	if (res != QCOMTEE_OK) {
		printf("  sendRequest: result %d\n", res);
		return res;
	}
	memcpy(cmd, pl, len);
	*ta_status = *(uint32_t *)(rsp_out + 28);
	if (talog) {
		/* TA log: NUL-separated strings after the command data. */
		uint8_t *lg = pl + len;
		for (size_t i = 0; i < 0x8000; ) {
			size_t n = strnlen((char *)lg + i, 0x8000 - i);
			if (n >= 4) printf("    TA| %.*s\n", (int)n, (char *)lg + i);
			{
				char *ln = (char *)lg + i, *q;
				if ((q = strstr(ln, "increase_rate=")))
					sscanf(q, "increase_rate=%d, overlay=%d", &g_inc, &g_ov);
				if ((q = strstr(ln, "img_quality=")))
					sscanf(q, "img_quality=%d", &g_q);
				if (strstr(ln, "maybe a logo template")) g_logo = 1;
				if ((q = strstr(ln, "raw_data_mean=")))
					sscanf(q, "raw_data_mean=%d", &g_raw);
				/* The TA's own count (gf_algo_do_enroll) runs one step ahead of the
				 * samples_remaining in the reply, which stays at 1 when it is done. */
				if ((q = strstr(ln, "remaining_press_count=")))
					sscanf(q, "remaining_press_count=%d", &g_rpc);
			}
			i += n + 1;
		}
	}
	return 0;
}

/* Plain QSEECom_send_cmd on any compat app object (no memory objects). */
static int send_plain(struct qcomtee_object *obj, void *req, uint32_t reqlen,
		      void *rsp, uint32_t rsplen)
{
	uint8_t req_out[512];
	uint32_t is64 = 1;
	struct qcomtee_param p[10];
	qcomtee_result_t res;

	p[0].attr = QCOMTEE_UBUF_INPUT;  p[0].ubuf.addr = req;  p[0].ubuf.size = reqlen;
	p[1].attr = QCOMTEE_UBUF_INPUT;  p[1].ubuf.addr = rsp;  p[1].ubuf.size = rsplen;
	p[2].attr = QCOMTEE_UBUF_INPUT;  p[2].ubuf.addr = NULL; p[2].ubuf.size = 0;
	p[3].attr = QCOMTEE_UBUF_INPUT;  p[3].ubuf.addr = &is64; p[3].ubuf.size = 4;
	p[4].attr = QCOMTEE_UBUF_OUTPUT; p[4].ubuf.addr = req_out; p[4].ubuf.size = reqlen;
	p[5].attr = QCOMTEE_UBUF_OUTPUT; p[5].ubuf.addr = rsp; p[5].ubuf.size = rsplen;
	for (int i = 6; i < 10; i++) {
		p[i].attr = QCOMTEE_OBJREF_INPUT;
		p[i].object = QCOMTEE_OBJECT_NULL;
	}
	if (qcomtee_object_invoke(obj, 0, p, 10, &res))
		return -1;
	return res;
}

/* Ask the keymaster TA built into QTEE for the fingerprint auth-token HMAC
 * key (cmd 0x205, auth type 2), as CaEntry::fetchHmacKeyFromKeyMaster does.
 * The 256-byte reply goes as-is at 0x20 of Goodix command 1000/10. */
static int fetch_km_hmac(uint8_t *out256)
{
	struct qcomtee_param p[3];
	qcomtee_result_t res;
	uint32_t info = 0, req[2] = { 0x205, 2 };
	int r;

	p[0].attr = QCOMTEE_UBUF_INPUT;
	p[0].ubuf.addr = "keymaster64"; p[0].ubuf.size = 11;
	p[1].attr = QCOMTEE_UBUF_OUTPUT; p[1].ubuf.addr = &info; p[1].ubuf.size = 4;
	p[2].attr = QCOMTEE_OBJREF_OUTPUT;
	if (qcomtee_object_invoke(loader, 2, p, 3, &res) || res) {
		printf("  keymaster64 lookupTA: result %d (not loaded?)\n", res);
		return -1;
	}
	printf("  keymaster64 found (info %u)\n", info);
	memset(out256, 0, 256);
	r = send_plain(p[2].object, req, sizeof(req), out256, 256);
	printf("  keymaster 0x205 -> %d, status=%d offset=%u len=%u\n", r,
	       *(int32_t *)out256, *(uint32_t *)(out256 + 4), *(uint32_t *)(out256 + 8));
	qcomtee_object_refs_dec(p[2].object);
	return r ? r : *(int32_t *)out256;
}

/* Build a command: header {u8 reset_flag; u32 target @4; u32 cmd @8;
 * u32 result @12; u8 flag @16}, data from 0x20. */
static int gf_cmd(const char *name, uint32_t target, uint32_t id, void *buf,
		  uint32_t len, int dump)
{
	uint8_t *b = buf;
	uint32_t ta_status = 0, result;
	int r;

	*(uint32_t *)(b + 4) = target;
	*(uint32_t *)(b + 8) = id;
	b[0] = 0;
	r = send_cmd(buf, len, &ta_status);
	result = *(uint32_t *)(b + 12);
	printf("[%u/%u %s] send=%d ta_status=%u result=%u (0x%x) reset_flag=%u\n",
	       target, id, name, r, ta_status, result, result, b[0]);
	if (dump && len > 0x20)
		hexdump(b + 0x20, (len - 0x20) > (unsigned)dump ? (unsigned)dump : len - 0x20);
	if (b[0])
		fp_ioctl(FP_IOC_RESET, "reset (reset_flag)");
	if (r) return -1;
	if (ta_status) return (int)ta_status;
	return (int)result;
}

/* --- touchscreen: wait for a finger inside the sensor circle ------------- */
struct input_event { /* 64-bit layout */
	long sec, usec;
	uint16_t type;
	uint16_t code;
	int32_t value;
};
#define EV_SYN 0
#define EV_ABS 3
#define ABS_MT_SLOT        0x2f
#define ABS_MT_TOUCH_MAJOR 0x30
#define ABS_MT_POSITION_X  0x35
#define ABS_MT_POSITION_Y  0x36
#define ABS_MT_TRACKING_ID 0x39

static int touchfd = -1;
static int t_down, t_x, t_y, t_major; /* slot-0 contact state, panel pixels */

/* read touch events until slot-0 down-state becomes want, or timeout.
 * returns 1 on the wanted transition, 0 on timeout, -1 on error. */
static int wait_touch(int want, int timeout_ms)
{
	struct pollfd pfd = { .fd = touchfd, .events = POLLIN };
	static int slot;
	uint64_t end = now_ms() + timeout_ms;

	if (t_down == want) return 1;
	for (;;) {
		int left = (int)(end - now_ms());
		if (left <= 0) return 0;
		int pr = poll(&pfd, 1, left);
		if (pr < 0) return -1;
		if (pr == 0) return 0;
		struct input_event ev[32];
		ssize_t n = read(touchfd, ev, sizeof(ev));
		if (n <= 0) return -1;
		for (size_t i = 0; i < n / sizeof(ev[0]); i++) {
			if (ev[i].type == EV_ABS) {
				switch (ev[i].code) {
				case ABS_MT_SLOT: slot = ev[i].value; break;
				case ABS_MT_TRACKING_ID:
					if (slot == 0) t_down = ev[i].value != -1;
					break;
				case ABS_MT_POSITION_X:
					if (slot == 0) t_x = ev[i].value / TOUCH_SCALE;
					break;
				case ABS_MT_POSITION_Y:
					if (slot == 0) t_y = ev[i].value / TOUCH_SCALE;
					break;
				case ABS_MT_TOUCH_MAJOR:
					if (slot == 0) t_major = ev[i].value / TOUCH_SCALE;
					break;
				}
			} else if (ev[i].type == EV_SYN && ev[i].code == 0) {
				if (t_down == want) return 1;
			}
		}
	}
}

/* GF_SENSOR_CX / GF_SENSOR_CY override the centre (experiments: where the real
 * sensor sits relative to the Android icon position). */
static int sensor_c(const char *env, int def)
{
	const char *v = getenv(env);
	return v ? atoi(v) : def;
}

static int in_sensor(void)
{
	int dx = t_x - sensor_c("GF_SENSOR_CX", SENSOR_CX_DEF);
	int dy = t_y - sensor_c("GF_SENSOR_CY", SENSOR_CY_DEF);
	return dx * dx + dy * dy <= SENSOR_GATE_R * SENSOR_GATE_R;
}

#define BL_DIR "/sys/class/backlight/ae94000.dsi.0"
/* Our panel driver (patch 0002) adds this: "1" forces global HBM (DCS 0xfff),
 * the calibrated brightness Goodix expects for the optical sensor; "0"
 * restores the normal backlight level. Absent on an un-patched kernel. */
#define FP_HBM_NODE BL_DIR "/device/fp_hbm"

static int fp_hbm(int on)
{
	int fd = open(FP_HBM_NODE, O_WRONLY);
	if (fd < 0) return -1;              /* kernel without the HBM patch */
	int r = write(fd, on ? "1\n" : "0\n", 2);
	close(fd);
	return r < 0 ? -1 : 0;
}

/* force the panel to full brightness (optical sensor needs the light):
 * global HBM if the driver supports it, else the normal backlight maximum. */
static void backlight_max(void)
{
	char buf[32];
	if (fp_hbm(1) == 0) return;
	int fd = open(BL_DIR "/max_brightness", O_RDONLY);
	if (fd < 0) return;
	int n = read(fd, buf, sizeof(buf) - 1);
	close(fd);
	if (n <= 0) return;
	fd = open(BL_DIR "/brightness", O_WRONLY);
	if (fd < 0) return;
	if (write(fd, buf, n) < 0) { /* ignore */ }
	close(fd);
}

/* Sensor configuration returned by 1002/2 (sensorInit reply, 0x1d8 bytes at +0x20);
 * the HAL keeps it in HalContext+72 and reads its switches from there. */
static uint8_t cfg[0x1d8];
static unsigned press_count;   /* good captures of this enroll (HAL: core+340) */

static int env_int(const char *name, int def)
{
	const char *v = getenv(name);
	return v && *v ? atoi(v) : def;
}

/* 1002/105 and 1002/106 (DelmarSensor::setExposureTime / getExposureTime), request of 0x40:
 * float at +0x20, u8 at +0x3c (second argument of the HAL method, which its one-argument
 * version leaves at the default). The HAL refuses anything under 0.5. The unit is not known;
 * the value read back before the first change gives the scale.
 * GF_EXPO=<float> sets it, GF_EXPO=xN multiplies the current value by N. */
static void exposure(void)
{
	uint8_t b[0x40];
	const char *v = getenv("GF_EXPO");
	float cur = 0, want;

	if (!v || !*v) return;   /* nothing asked: keep the HAL's sequence as it is */
	memset(b, 0, sizeof(b));
	if (gf_cmd("getExposureTime", T_SENSOR, 106, b, sizeof(b), 0) == 0)
		memcpy(&cur, b + 0x20, 4);
	printf("== exposure now: %f\n", cur);
	want = *v == 'x' ? cur * strtof(v + 1, NULL) : strtof(v, NULL);
	if (!(want >= 0.5f)) {
		printf("== exposure %f refused (the HAL needs 0.5 or more)\n", want);
		return;
	}
	memset(b, 0, sizeof(b));
	memcpy(b + 0x20, &want, 4);
	b[0x3c] = env_int("GF_EXPO_FLAG", 0);
	gf_cmd("setExposureTime", T_SENSOR, 105, b, sizeof(b), 0);
	memset(b, 0, sizeof(b));
	if (gf_cmd("getExposureTime", T_SENSOR, 106, b, sizeof(b), 0) == 0)
		memcpy(&cur, b + 0x20, 4);
	printf("== exposure asked %f, now %f\n", want, cur);
}

/* DumpEngine::dumpData / fetchFile (what DelmarHalDump uses; the TA has only this version 2),
 * 1004/0, request of 0x64104: u8 version 2 at +0x20, +0x24 = 1 to start and 0 to fetch, what to
 * dump at +0x28 (0 device info, 1 enroll, 2 authenticate), a time stamp string at +0x64038. The
 * reply to the start has the number of files at +0x640b8. Each is then fetched with its index at
 * +0x640bc and 1 at +0x640c0 for its first piece: data from +0x2c, length at +0x6402c, total at
 * +0x64030, whether more follows at +0x64034. The first 0x100 bytes of a file are its name.
 * Ask before 1001/26, which frees the authentication data.
 * GF_DUMP=<dir> writes the files there. THEY CAN HOLD FINGERPRINT IMAGES: use a directory in RAM,
 * delete them when done, never copy them off the phone. */
#define DUMP_MAX 0x64000u
static void dump_data(int op, int n)
{
	static uint8_t d[0x64104];
	const char *dir = getenv("GF_DUMP");
	uint32_t files, i;

	if (!dir || !*dir) return;
	memset(d, 0, sizeof(d));
	d[0x20] = 2;
	*(uint32_t *)(d + 0x24) = 1;
	*(uint32_t *)(d + 0x28) = op;
	snprintf((char *)d + 0x64038, 0x40, "press%03d", n);
	if (gf_cmd("dumpStart", T_DUMP, 0, d, sizeof(d), 0)) return;
	files = *(uint32_t *)(d + 0x640b8);
	printf("== dump: %u files\n", files);
	for (i = 0; i < files && i < 64; i++) {
		uint32_t done = 0, total = 0, len, more;
		char path[512], name[0x101];
		int fd = -1, first = 1;

		do {
			memset(d + 0x2c, 0, DUMP_MAX);
			d[0x20] = 2;
			*(uint32_t *)(d + 0x24) = 0;
			*(uint32_t *)(d + 0x28) = op;
			*(uint32_t *)(d + 0x640b8) = files;
			*(uint32_t *)(d + 0x640bc) = i;
			*(uint32_t *)(d + 0x640c0) = first;
			if (gf_cmd("dumpFetch", T_DUMP, 0, d, sizeof(d), 0)) break;
			len = *(uint32_t *)(d + 0x6402c);
			if (first) total = *(uint32_t *)(d + 0x64030);
			more = *(uint32_t *)(d + 0x64034);
			if (!len || len > DUMP_MAX || done + len > total || (first && len < 0x100)) {
				printf("== dump: odd length %u (done %u of %u)\n", len, done, total);
				break;
			}
			if (first) {
				memcpy(name, d + 0x2c, 0x100);
				name[0x100] = 0;
				for (char *c = name; *c; c++)
					if (!strchr("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_", *c))
						*c = *c == '.' && c != name ? '.' : '_';
				snprintf(path, sizeof(path), "%s/op%d-%03d-%02u-%.200s", dir, op, n, i, name);
				fd = open(path, O_CREAT | O_WRONLY | O_NOFOLLOW | O_TRUNC, 0600);
				if (fd < 0) { perror(path); break; }
			}
			if (write(fd, d + 0x2c + (first ? 0x100 : 0), len - (first ? 0x100 : 0)) < 0)
				perror(path);
			done += len;
			first = 0;
		} while (more && done < total);
		if (fd >= 0) close(fd);
		printf("== dump: %s, %u bytes\n", done ? path : "(nothing)", done);
	}
}

/* one capture: captureImage(op) then readImage. op 1=enroll, 2=auth.
 * retry: only for auth, how many times this press has been tried already. */
static int do_capture(int op, int retry)
{
	static uint8_t cap[0x60], rd[0x58];
	int r;
	backlight_max();
	memset(cap, 0, sizeof(cap));
	*(uint32_t *)(cap + 0x24) = op;   /* i_operation */
	*(uint32_t *)(cap + 0x20) = retry;
	*(uint64_t *)(cap + 0x30) = 1;    /* valid_sensor_ids */
	if (op == 2 && retry)             /* long exposure on a retry, if the config allows it */
		*(uint32_t *)(cap + 0x3c) = cfg[172] & 1;
	if (op == 1) {                    /* as DelmarSensor::captureImage does */
		*(uint32_t *)(cap + 0x3c) = (cfg[172] >> 1) & 1;
		*(uint32_t *)(cap + 0x4c) = press_count + 1;  /* setValidEnrollPressCount */
	}
	*(uint32_t *)(cap + 0x44) = 1;    /* setCoordinateInfo() was called */
	r = gf_cmd("captureImage", T_SENSOR, 3, cap, sizeof(cap), 0x40);
	if (r) return r;
	memset(rd, 0, sizeof(rd));
	*(uint64_t *)(rd + 0x20) = 1;     /* valid_sensor_ids */
	/* The same for both operations: 1 only with one sensor and cfg[176] >= 1. Until
	 * 2026-12-16 auth always sent 1, so it was not read the way the templates were. */
	rd[0x28] = cfg[176] >= 1;
	/* Touch info for the TA, as the HAL's DelmarSensor::readImage copies it (req +0x2c:
	 * gf_delmar_coordinate_info_t, x@+0x2c y@+0x30; +0x44 major, +0x48 minor,
	 * +0x4c orientation). With zeros the TA believes every press is at the same spot
	 * (overlay=100, no new area). GF_COORD=0 off, 1 relative to the sensor centre
	 * (default), 2 absolute panel pixels.
	 * Note: on the stock phone the finger-down path is dealFingerPressDown(), which takes
	 * x/y from gf_sensors.conf (absent here), i.e. GF_COORD=0. */
	{
		const char *m = getenv("GF_COORD");
		int mode = m ? atoi(m) : 1;
		if (mode) {
			int32_t x = t_x, y = t_y;
			if (mode == 1) {
				x -= sensor_c("GF_SENSOR_CX", SENSOR_CX_DEF);
				y -= sensor_c("GF_SENSOR_CY", SENSOR_CY_DEF);
				/* the touch centroid sits to the right of the real contact */
				x -= sensor_c("GF_COORD_BX", 0);
				y -= sensor_c("GF_COORD_BY", 0);
			}
			*(int32_t *)(rd + 0x2c) = x;
			*(int32_t *)(rd + 0x30) = y;
			*(int32_t *)(rd + 0x44) = t_major;
			*(int32_t *)(rd + 0x48) = t_major;
			printf("   coord mode %d: press (%d,%d) major=%d\n", mode, x, y, t_major);
		}
	}
	return gf_cmd("readImage", T_SENSOR, 101, rd, sizeof(rd), 0x38);
}

/* 1001/29 enrollEnd: gid @0x20, fid @0x24, temperature u16 @0x28, remaining u16 @0x2a. */
static void enroll_end(uint32_t gid, uint32_t fid, int remaining)
{
	uint8_t e[0x2c] = { 0 };
	*(uint32_t *)(e + 0x20) = gid;
	*(uint32_t *)(e + 0x24) = fid;
	*(uint16_t *)(e + 0x28) = env_int("GF_TEMP", 30);
	*(uint16_t *)(e + 0x2a) = remaining;
	gf_cmd("enrollEnd", T_ALGO, 29, e, sizeof(e), 0);
}

/* What the HAL does on each finger down while enrolling (FingerprintCore::onEnrollDownEvt
 * with the Delmar overrides, read from libgf_hal.so):
 *   onEnrollStart        1001/22 (clear ids), wakeup 1002/9, startAEC 1002/107 if cfg[456]
 *   capture + read       1002/3, 1002/101
 *   enrollImage          1001/1 with a request that is NEW and zeroed for every press
 *   onAfterEnrollAlgo    1001/24 ONLY if the reply asks for it (byte 0x88) from the 2nd
 *                        press on; if it succeeds the enroll is over (remaining = 0)
 *   remaining == 0       saveTemplates 1000/9 at once (before cancel / postEnroll), enrollEnd
 *   otherwise            if the reply says io_enr_stage (0xac) != 0, enrollImage AGAIN with
 *                        the same request and the same image, then enrollEnd
 *   onEnrollStop         sleep 1002/8
 * Until 2026-12-16 gfctl kept the request across presses and never made the second call, so
 * that second half was fed the image of the next press.
 * Returns the TA result; *remaining is updated, *saved = 1 once the finger is stored. */
static int enroll_press(int *remaining, uint32_t *fid, int *saved)
{
	uint8_t c[0xb8], b[0x38];
	int r, aec = env_int("GF_AEC", -1);

	memset(b, 0, sizeof(b));
	gf_cmd("clearSensorIds", T_ALGO, 22, b, 0x38, 0);
	if (env_int("GF_SLEEP", 1)) {
		memset(b, 0, 0x24);
		b[0x21] = 0xff;
		gf_cmd("wakeup", T_SENSOR, 9, b, 0x24, 4);
	}
	if (aec < 0) aec = *(uint32_t *)(cfg + 456) > 0;
	if (aec) {
		backlight_max();
		memset(b, 0, 0x24);
		gf_cmd("startAEC", T_SENSOR, 107, b, 0x24, 4);
	}

	r = do_capture(1, 0);
	if (r) goto out;
	press_count++;

	memset(c, 0, sizeof(c));
	*(uint16_t *)(c + 0x2c) = *(uint32_t *)(cfg + 8);
	*(uint64_t *)(c + 0x30) = 1;            /* setEnrollSensorIds */
	c[0x38] = 1;                            /* setFirstSensor(true) */
	*(uint32_t *)(c + 0x3c) = env_int("GF_TEMP", 30);  /* detectTemperature(), deg C */
	r = gf_cmd("enrollImage", T_ALGO, 1, c, sizeof(c), 0x98);
	if (r) goto out;

	uint32_t gid = *(uint32_t *)(c + 0x20);
	*fid = *(uint32_t *)(c + 0x24);
	*remaining = *(uint16_t *)(c + 0x2c);
	printf("== first call: remaining=%d stage=%u finish_flag=%u\n", *remaining, c[0xac], c[0x88]);

	if (press_count > 1 && c[0x88] >= 1) {
		memset(b, 0, 0x2c);
		*(uint32_t *)(b + 0x20) = gid;
		*(uint32_t *)(b + 0x24) = *fid;
		*(uint16_t *)(b + 0x28) = *remaining;
		if (gf_cmd("finishEnroll", T_ALGO, 24, b, 0x2c, 0) == 0)
			*remaining = 0;
	}
	if (*remaining == 0) {
		memset(b, 0, 0x28);
		*(uint32_t *)(b + 0x20) = gid;
		*(uint32_t *)(b + 0x24) = *fid;
		r = gf_cmd("saveTemplates", T_CORE, 9, b, 0x28, 0);
		*saved = r == 0;
		printf("== saveTemplates(group %u, finger %u) -> %d %s\n", gid, *fid, r,
		       r ? "" : "ENROLLED OK");
	} else if (c[0xac]) {
		int r2 = gf_cmd("enrollImage(2)", T_ALGO, 1, c, sizeof(c), 0x98);
		printf("== second call -> %d: remaining=%u stage=%u finish_flag=%u\n", r2,
		       *(uint16_t *)(c + 0x2c), c[0xac], c[0x88]);
	}
	enroll_end(gid, *fid, *remaining);
out:
	if (env_int("GF_SLEEP", 1)) {
		memset(b, 0, 0x20);
		gf_cmd("sleep", T_SENSOR, 8, b, 0x20, 0);
	}
	return r;
}

/* What the HAL does on each finger down while authenticating (FingerprintCore::onAuthDownEvt
 * with the Delmar overrides, read from libgf_hal.so):
 *   onAuthStart          wakeup 1002/9, startAEC 1002/107 if cfg[456]
 *   onBeforeAuthCapture  1001/22 (clear ids)
 *   capture + read       1002/3, 1002/101
 *   authImage            1001/2, 0xf0 bytes: retry @0x20, auth type @0x28, u8 2 @0x5c,
 *                        sensor ids u64 @0x90, first sensor @0x98, temperature @0x9c
 *   onAfterAuthAlgo      1001/22 with the ids
 *   needRetry            again from the capture, up to cfg[32] times, while the finger is down
 *   onAuthStop           1000/17 (result, finger, retries), sleep 1002/8, 1001/26
 * Left out: the study step after a match (1000/12), which changes the stored templates.
 * Returns the TA result: 0 = match, 1008 = no match. */
static int auth_press(int n)
{
	uint8_t c[0xf0], b[0x38];
	int r, retry, aec = env_int("GF_AEC", -1);
	int max = env_int("GF_AUTH_RETRY", *(uint32_t *)(cfg + 32));

	if (max < 0 || max > 5) max = 5;
	memset(c, 0, sizeof(c));
	memset(b, 0, 0x24);
	b[0x21] = 0xff;
	gf_cmd("wakeup", T_SENSOR, 9, b, 0x24, 4);
	if (aec < 0) aec = *(uint32_t *)(cfg + 456) > 0;
	if (aec) {
		backlight_max();
		memset(b, 0, 0x24);
		gf_cmd("startAEC", T_SENSOR, 107, b, 0x24, 4);
	}
	for (retry = 0; ; retry++) {
		memset(b, 0, sizeof(b));
		gf_cmd("clearSensorIds", T_ALGO, 22, b, 0x38, 0);
		r = do_capture(2, retry);
		if (r) break;

		*(uint32_t *)(c + 0x20) = retry;
		*(uint32_t *)(c + 0x28) = 1;            /* auth type, the HAL's default */
		c[0x40] = 0;
		c[0x59] = c[0x5a] = c[0x5b] = 0;
		c[0x5c] = 2;
		*(uint64_t *)(c + 0x90) = 1;            /* setAuthSensorIds */
		c[0x98] = 1;                            /* setFirstSensor(true) */
		*(uint32_t *)(c + 0x9c) = env_int("GF_TEMP", 30);
		r = gf_cmd("authImage", T_ALGO, 2, c, sizeof(c), 0xd0);
		printf("== try %d -> %d (%s) finger=%u\n", retry, r,
		       r == 0 ? "MATCH" : r == 1008 ? "no match" : "?", *(uint32_t *)(c + 0x34));

		memset(b, 0, sizeof(b));
		*(uint64_t *)(b + 0x28) = 1;            /* study ids */
		*(uint64_t *)(b + 0x30) = 1;            /* valid ids */
		gf_cmd("updateSensorIds", T_ALGO, 22, b, 0x38, 0);
		if (r != 1008 || retry >= max) break;
		if (touchfd >= 0 && wait_touch(0, 1) == 1) break;       /* finger gone */
	}
	memset(b, 0, sizeof(b));
	*(uint32_t *)(b + 0x20) = r;
	*(uint32_t *)(b + 0x24) = *(uint32_t *)(c + 0x34);
	*(uint32_t *)(b + 0x28) = retry;
	gf_cmd("authEnd", T_CORE, 17, b, 0x38, 0x18);
	memset(b, 0, 0x20);
	gf_cmd("sleep", T_SENSOR, 8, b, 0x20, 0);
	dump_data(2, n);
	memset(b, 0, 0x20);
	gf_cmd("destroyAuth", T_ALGO, 26, b, 0x20, 0);
	return r;
}

/* scan: where is the sensor really? Without a finger, moves a small disc over the panel
 * (fp-circle/shell.qml follows /run/gf-disc: "cx cy r", panel pixels) and prints how much
 * light the sensor gets (raw_data_mean, which the TA logs while authenticating).
 * GF_SCAN = "cx,cy,r cx,cy,r ..." */
static void set_disc(int cx, int cy, int rad)
{
	FILE *f = fopen("/run/gf-disc.tmp", "w");
	if (!f) return;
	fprintf(f, "%d %d %d\n", cx, cy, rad);
	fclose(f);
	rename("/run/gf-disc.tmp", "/run/gf-disc");
}

static void scan(void)
{
	const char *p = getenv("GF_SCAN");
	int cx, cy, rad, n;

	while (p && sscanf(p, " %d,%d,%d%n", &cx, &cy, &rad, &n) == 3) {
		p += n;
		set_disc(cx, cy, rad);
		usleep(250000);
		g_raw = -1;
		int r = auth_press(0);
		printf("== scan %d %d %d raw=%d r=%d\n", cx, cy, rad, g_raw, r);
	}
}

static int load_ta(const char *path)
{
	struct qcomtee_object *mo;
	struct qcomtee_param p[3];
	qcomtee_result_t res;
	FILE *f = fopen(path, "rb");
	long size;

	if (!f) { perror(path); return -1; }
	fseek(f, 0, SEEK_END); size = ftell(f); rewind(f);
	if (qcomtee_memory_object_alloc(size, root, &mo)) return -1;
	if (fread(qcomtee_memory_object_addr(mo), 1, size, f) != (size_t)size)
		return -1;
	fclose(f);
	p[0].attr = QCOMTEE_UBUF_INPUT;
	p[0].ubuf.addr = "goodixfp"; p[0].ubuf.size = 8;
	p[1].attr = QCOMTEE_OBJREF_INPUT; p[1].object = mo;
	p[2].attr = QCOMTEE_OBJREF_OUTPUT;
	if (qcomtee_object_invoke(loader, 0, p, 3, &res)) return -1;
	qcomtee_memory_object_release(mo);
	printf("load TA: result %d\n", res);
	if (res) return res;
	app = p[2].object;
	return 0;
}

/* Map an Android path the TA asks for to our local copy. */
static void map_dir(const char *android, char *out, size_t n)
{
	const char *p;
	if ((p = strstr(android, "/persist/")))
		snprintf(out, n, "%s/%s", persist_root, p + 9);
	else if ((p = strstr(android, "/data/vendor/")))
		snprintf(out, n, "%s/%s", data_root, p + 13);
	else
		snprintf(out, n, "%s", android);
}

static int inject_file(const char *dir, const char *name)
{
	static uint8_t cmd[0x64030];
	char path[600];
	uint8_t *blob;
	uint32_t total, left, off = 0;
	FILE *f;
	long size;
	int r = 0, first = 1;

	snprintf(path, sizeof(path), "%s%s%s", dir,
		 dir[strlen(dir) - 1] == '/' ? "" : "/", name);
	f = fopen(path, "rb");
	if (!f) { printf("    (no %s)\n", path); return -1; }
	fseek(f, 0, SEEK_END); size = ftell(f); rewind(f);
	total = size + 0x100;
	blob = calloc(1, total);
	strncpy((char *)blob, name, 255);
	if (fread(blob + 0x100, 1, size, f) != (size_t)size) { fclose(f); free(blob); return -1; }
	fclose(f);
	left = total;
	while (left) {
		uint32_t chunk = left < 0x64000 ? left : 0x64000;
		memset(cmd, 0, sizeof(cmd));
		cmd[0x20] = first;
		memcpy(cmd + 0x21, blob + off, chunk);
		*(uint32_t *)(cmd + 0x64024) = chunk;
		*(uint32_t *)(cmd + 0x64028) = total;
		left -= chunk; off += chunk;
		*(uint32_t *)(cmd + 0x6402c) = left ? 1 : 0;
		printf("    inject %s (%ld bytes)\n", path, size);
		r = gf_cmd("injectFile", T_SYNC, 2, cmd, sizeof(cmd), 0);
		if (r) break;
		first = 0;
	}
	free(blob);
	return r;
}

int main(int argc, char **argv)
{
	const char *ta_path = "/home/ander/fp-re/goodixfp.mbn";
	uint8_t c[0x200];
	static uint8_t sync[0x37b8];
	int r, i;

	/* Copy all output to GF_LOG (~/fp-re/gfctl.log) as well as the terminal. */
	const char *log_path = getenv("GF_LOG") ? getenv("GF_LOG") : "/home/ander/fp-re/gfctl.log";
	char tee_cmd[512];
	snprintf(tee_cmd, sizeof(tee_cmd), "tee '%s'", log_path);
	FILE *tee = popen(tee_cmd, "w");
	if (tee) {
		dup2(fileno(tee), 1);
		dup2(fileno(tee), 2);
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	fpfd = open(TEE_FP_DEV, O_RDWR);
	if (fpfd < 0) { perror(TEE_FP_DEV); return 1; }
	fp_status();
	fp_ioctl(FP_IOC_POWER_ON, "power on");
	fp_status();

	root = test_get_root();
	env = test_get_client_env_object(root);
	loader = test_get_service_object(env, 122);
	if (loader == QCOMTEE_OBJECT_NULL) return 1;
	if (load_ta(ta_path)) goto off;
	if (qcomtee_memory_object_alloc(PAYLOAD_SIZE, root, &payload)) {
		printf("payload alloc failed\n");
		goto unload;
	}

	/* 1000/10: HMAC key, given as a keymaster-style reply
	 * {status, key offset, key len, key} at 0x20. */
	memset(c, 0, 0x120);
	if (fetch_km_hmac(c + 0x20)) {
		printf("  using a random key instead\n");
		memset(c, 0, 0x120);
		*(uint32_t *)(c + 0x24) = 12;
		*(uint32_t *)(c + 0x28) = 32;
		getrandom(c + 0x2c, 32, 0);
	}
	gf_cmd("setHmacKey", T_CORE, 10, c, 0x120, 32);

	/* 1002/9: wakeup, screen index 0xff. */
	memset(c, 0, 0x24);
	c[0x21] = 0xff;
	gf_cmd("wakeup", T_SENSOR, 9, c, 0x24, 4);

	/* 1002/0: sensor detector init, time in s; retry 0x458 after reset. */
	for (i = 0; i < 4; i++) {
		uint64_t t = time(NULL);
		memset(c, 0, 0x28);
		memcpy(c + 0x20, &t, 8);
		r = gf_cmd("detectorInit", T_SENSOR, 0, c, 0x28, 8);
		if (r != 0x458) break;
		fp_ioctl(FP_IOC_RESET, "reset");
	}

	memset(c, 0, 0x30);
	gf_cmd("detectSensor", T_SENSOR, 1, c, 0x30, 16);

	/* 1012/0: data sync init -> dirs and file list. */
	memset(sync, 0, sizeof(sync));
	r = gf_cmd("dataSyncInit", T_SYNC, 0, sync, sizeof(sync), 0);
	if (r == 0) {
		uint8_t *d = sync + 0x20;
		uint32_t n = *(uint32_t *)d;
		printf("  data sync: %u files\n", n);
		for (i = 0; i < 4; i++)
			if (d[6 + i * 256])
				printf("  dir[%d] = %s\n", i, (char *)d + 6 + i * 256);
		for (i = 0; i < (int)n && i < 50; i++) {
			uint8_t *e = d + 0x408 + i * 0x108;
			printf("  file type=%u flag=%u name=%s\n",
			       *(uint32_t *)e, e[4], (char *)e + 5);
		}
		for (i = 0; i < (int)n && i < 50; i++) {
			uint8_t *e = d + 0x408 + i * 0x108;
			uint32_t type = *(uint32_t *)e;
			char dir[512];
			if (type == 2 || type > 3) continue; /* templates: later */
			map_dir((char *)d + 6 + type * 256, dir, sizeof(dir));
			inject_file(dir, (char *)e + 5);
		}
	}

	/* 1002/2 DelmarSensor::init: 0x290 bytes; +646 = device unlocked. */
	static uint8_t si[0x290];
	memset(si, 0, sizeof(si));
	si[646] = 1;
	r = gf_cmd("sensorInit", T_SENSOR, 2, si, sizeof(si), 0);
	{
		uint32_t nsens = *(uint32_t *)(si + 512), idlen = *(uint32_t *)(si + 540);
		printf("  sensorInit: [504]=0x%x [508]=0x%x sensors=%u bytes=%u,%u,%u,%u"
		       " idlen=%u [544]=%u [548]=%u [632]=%u\n",
		       *(uint32_t *)(si + 504), *(uint32_t *)(si + 508), nsens,
		       si[516], si[517], si[518], si[519], idlen,
		       *(uint32_t *)(si + 544), si[548], *(uint32_t *)(si + 632));
		for (i = 0; i < (int)nsens && i < 4; i++) {
			printf("  sensor id[%d]:", i);
			hexdump(si + 0x208 + i * 18, idlen && idlen <= 18 ? idlen : 18);
		}
	}
	memcpy(cfg, si + 0x20, sizeof(cfg));
	printf("  config: enroll_samples[8]=%u [70]=%u [71]=%u [156]=%u [158]=%u [172]=0x%x"
	       " [176]=%u [214]=%u [284]=%u aec[456]=%u auth_retries[32]=%u\n",
	       *(uint32_t *)(cfg + 8), cfg[70], cfg[71], cfg[156], cfg[158], cfg[172],
	       cfg[176], cfg[214], cfg[284], *(uint32_t *)(cfg + 456),
	       *(uint32_t *)(cfg + 32));
	memset(c, 0, 0x28);
	gf_cmd("algoInit", T_ALGO, 0, c, 0x28, 8);

	/* 1000/0 setActiveGroup: gid at 0x20, template dir at 0x24. */
	memset(c, 0, 0x124);
	strcpy((char *)c + 0x24, "/data/vendor/goodix/");
	gf_cmd("setActiveGroup", T_CORE, 0, c, 0x124, 0);
	memset(c, 0, 0x20);
	gf_cmd("initFinish", T_CORE, 13, c, 0x20, 0);
	/* 1000/7 enumerate, as the HAL does after init: the TA logs "Fingerlist is null" for
	 * every enroll press and fingerFeatureRegister fails once 21 templates are reached.
	 * GF_ENUM=0 skips it. */
	if (!getenv("GF_ENUM") || atoi(getenv("GF_ENUM"))) {
		memset(c, 0, 0x74);
		gf_cmd("enumerate", T_CORE, 7, c, 0x74, 0x54);
	}

	exposure();
	const char *mode = argc > 1 ? argv[1] : "";
	int do_enroll = !strcmp(mode, "enroll");
	int do_auth = !strcmp(mode, "auth");
	int do_cap = !strcmp(mode, "capture");

	if (!strcmp(mode, "scan")) {
		memset(c, 0, 0x38);
		gf_cmd("authenticate", T_CORE, 1, c, 0x38, 0);
		backlight_max();
		set_disc(558, 1858, 94);   /* the file must exist before the disc starts watching it */
		{ int rf = open("/run/gf-ready", O_CREAT | O_WRONLY, 0644); if (rf >= 0) close(rf); }
		sleep(4);                  /* the disc's process takes a moment to start */
		setenv("GF_AUTH_RETRY", "0", 1);
		scan();
		memset(c, 0, 0x20);
		gf_cmd("cancel", T_CORE, 8, c, 0x20, 0);
		fp_hbm(0);
	}

	if (do_enroll || do_auth || do_cap) {
		touchfd = open(TOUCH_DEV, O_RDONLY);
		if (touchfd < 0) perror(TOUCH_DEV);
		/* grab the touchscreen so our scan taps don't reach the
		 * compositor (otherwise they hit the on-screen keyboard). */
		else if (ioctl(touchfd, 0x40044590 /* EVIOCGRAB */, 1))
			perror("EVIOCGRAB");

		if (do_enroll) {
			/* 1000/2 preEnroll: may seed the enroll challenge/token. */
			memset(c, 0, 0x28);
			gf_cmd("preEnroll", T_CORE, 2, c, 0x28, 0x8);
			/* 1000/3 enroll: gid @0x20, hw_auth_token (69 B) @0x25.
			 * We have no Gatekeeper HAT, so send it zeroed and see
			 * whether the TA still lets enrollment proceed. */
			memset(c, 0, 0x70);
			gf_cmd("enroll", T_CORE, 3, c, 0x70, 0);
		} else {
			/* 1000/1 authenticate: gid @0x20, operation id @0x28. */
			memset(c, 0, 0x38);
			gf_cmd("authenticate", T_CORE, 1, c, 0x38, 0);
		}

		int op = do_enroll ? 1 : 2;
		int samples = do_enroll ? 160 : 5;
		int remaining = -1, saved = 0;
		printf("== %s: press the lit circle and LIFT, moving the finger a\n"
		       "   little each time (centre, edges, tip, rotate).\n", mode);
		for (int s = 0; s < samples; s++) {
			if (touchfd >= 0) {
				printf("-- waiting for finger down (sample %d)\n", s);
				if (do_enroll) write_status(remaining);
				{ int rf = open("/run/gf-ready", O_CREAT | O_WRONLY, 0644); if (rf >= 0) close(rf); }  /* cue for fp-test.sh: show the disc */
				if (wait_touch(1, 180000) <= 0) {
					printf("-- timeout waiting for finger\n");
					break;
				}
				/* Capture fires at the first contact, when the finger has barely landed
				 * (major 1-6) and the sensor sees a dirty image (1014). Let the contact
				 * settle: wait until it is big enough (>= SETTLE_MAJOR) or 700 ms. */
				{
					int lifted = 0;
					for (int w = 0; w < 24; w++) {
						if (wait_touch(0, 30) == 1) { lifted = 1; break; }
						if (t_major >= SETTLE_MAJOR && w >= 3) break;
					}
					if (lifted) { printf("-- lifted before the contact settled\n"); s--; continue; }
				}
				printf("-- touch at panel (%d,%d) major=%d in_sensor=%d\n",
				       t_x, t_y, t_major, in_sensor());
				if (!in_sensor()) { wait_touch(0, 5000); s--; continue; }
			} else {
				printf("-- (no touch dev) capturing in 2 s\n");
			}
			if (do_enroll) {
				int prev = remaining;
				uint32_t fid = 0;
				g_logo = 0; g_inc = g_ov = g_q = -1;
				r = enroll_press(&remaining, &fid, &saved);
				if (r != 0 || g_logo)
					snprintf(g_msg, sizeof g_msg, "No valida: apoya la yema entera y firme");
				else if (prev < 0 || remaining < prev)
					snprintf(g_msg, sizeof g_msg, "Contada");
				else
					snprintf(g_msg, sizeof g_msg, "Repetida: mueve el dedo a otra zona");
				printf("== enroll sample %d -> %d, remaining=%d finger_id=%u\n",
				       s, r, remaining, fid);
				dump_data(1, s);
				if (remaining == 0) {
					write_status(remaining);
					if (touchfd >= 0) wait_touch(0, 5000);
					break;
				}
			} else if (do_auth) {
				r = auth_press(s);
				printf("== auth %d -> %d (%s)\n", s, r,
				       r == 0 ? "MATCH" : r == 1008 ? "no match" : "?");
			} else {
				do_capture(op, 0);
			}
			if (touchfd >= 0) wait_touch(0, 5000); /* finger up */
		}

		memset(c, 0, 0x20);
		gf_cmd("cancel", T_CORE, 8, c, 0x20, 0);
		if (do_enroll) {
			memset(c, 0, 0x20);
			gf_cmd("postEnroll", T_CORE, 4, c, 0x20, 0);
			printf("== enroll %s (remaining=%d, %u good captures)\n",
			       saved ? "SAVED" : "NOT SAVED", remaining, press_count);
		}
		fp_hbm(0);                 /* leave global HBM */
		if (touchfd >= 0) close(touchfd);
	}

	qcomtee_memory_object_release(payload);
unload:
	qcomtee_object_refs_dec(app);
off:
	fp_ioctl(FP_IOC_POWER_OFF, "power off");
	fflush(stdout);
	chown(log_path, 1000, 1000);
	if (tee) { close(1); close(2); pclose(tee); }
	return 0;
}
