// Minimal rmmod: delete_module(name, O_NONBLOCK). See insmod.c.
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <sys/syscall.h>
int main(int argc, char **argv) {
	if (argc < 2) { fprintf(stderr, "uso: rmmod modulo\n"); return 2; }
	int ret = 0;
	for (int i = 1; i < argc; i++) {
		char name[64];
		snprintf(name, sizeof(name), "%s", argv[i]);
		for (char *c = name; *c; c++)
			if (*c == '-') *c = '_';
		if (syscall(SYS_delete_module, name, O_NONBLOCK)) {
			fprintf(stderr, "%s: %s\n", name, strerror(errno));
			ret = 1;
		}
	}
	return ret;
}
