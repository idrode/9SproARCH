// Reboots into the bootloader (fastboot): reboot(2) with the "bootloader"
// argument, which the PMIC reboot-mode driver stores for the ABL.
#include <stdio.h>
#include <unistd.h>
#include <linux/reboot.h>
#include <sys/syscall.h>
int main(int argc, char **argv)
{
	const char *arg = argc > 1 ? argv[1] : "bootloader";
	sync();
	syscall(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2,
		LINUX_REBOOT_CMD_RESTART2, arg);
	perror("reboot");
	return 1;
}
