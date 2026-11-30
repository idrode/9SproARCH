// Minimal insmod: finit_module(fd, params, 0). The initramfs has no
// kmod, whose libraries (libcrypto) would not fit in init_boot.
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <sys/syscall.h>
int main(int argc, char **argv) {
	if (argc < 2) { fprintf(stderr, "uso: insmod mod.ko [params]\n"); return 2; }
	int fd = open(argv[1], O_RDONLY | O_CLOEXEC);
	if (fd < 0) { perror(argv[1]); return 1; }
	const char *p = argc > 2 ? argv[2] : "";
	if (syscall(SYS_finit_module, fd, p, 0)) {
		fprintf(stderr, "%s: %s\n", argv[1], strerror(errno));
		return errno == EEXIST ? 0 : 1;
	}
	return 0;
}
