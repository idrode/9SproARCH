// SPDX-License-Identifier: GPL-2.0
/*
 * nx769j-pshold: make "power off" power off on the RedMagic 9S Pro.
 *
 * The PMK8550 PON (gen3) keeps the PS_HOLD reset type in its PON_PBS
 * block: PS_HOLD_SW_CTL (0x852) and PS_HOLD_RESET_CTL2 (0x853, bit 7 =
 * enable). The bootloader leaves it at warm reset (1), so PSCI SYSTEM_OFF
 * reboots the phone. Mainline only sets the type for older PMICs, from a
 * reboot notifier; on this phone a write that late (reboot notifier or
 * power off prepare handler) has no effect, while one made with the
 * system still running does.
 *
 * Loading this module selects shutdown (4). nx769j-pshold.service loads
 * it at the start of a power off only; restarts keep warm reset.
 */
#include <linux/delay.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>
#include <linux/regmap.h>

#define PS_HOLD_SW_CTL		0x852
#define PS_HOLD_RESET_CTL2	0x853
#define  PS_HOLD_ENABLE		BIT(7)
#define  PS_HOLD_TYPE_MASK	0x0f
#define  PS_HOLD_TYPE_SHUTDOWN	4

static int __init nx769j_pshold_init(void)
{
	struct platform_device *pdev;
	struct device_node *np;
	struct regmap *map;
	unsigned int val;
	int err;

	np = of_find_compatible_node(NULL, NULL, "qcom,pmk8350-pon");
	if (!np)
		return -ENODEV;
	pdev = of_find_device_by_node(np);
	of_node_put(np);
	if (!pdev)
		return -ENODEV;
	map = dev_get_regmap(pdev->dev.parent, NULL);
	put_device(&pdev->dev);
	if (!map)
		return -ENODEV;

	/* The enable bit needs 3 sleep clock cycles between writes */
	err = regmap_update_bits(map, PS_HOLD_RESET_CTL2, PS_HOLD_ENABLE, 0);
	usleep_range(100, 1000);
	err = err ?: regmap_update_bits(map, PS_HOLD_SW_CTL, PS_HOLD_TYPE_MASK,
					PS_HOLD_TYPE_SHUTDOWN);
	err = err ?: regmap_update_bits(map, PS_HOLD_RESET_CTL2,
					PS_HOLD_ENABLE, PS_HOLD_ENABLE);
	if (err)
		return err;

	regmap_read(map, PS_HOLD_SW_CTL, &val);
	pr_info("nx769j-pshold: PS_HOLD reset type %#x (shutdown)\n", val);
	return 0;
}

static void __exit nx769j_pshold_exit(void)
{
}

module_init(nx769j_pshold_init);
module_exit(nx769j_pshold_exit);
MODULE_DESCRIPTION("RedMagic 9S Pro: PMIC PS_HOLD reset type to shutdown");
MODULE_LICENSE("GPL");
