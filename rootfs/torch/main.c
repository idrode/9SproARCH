// SPDX-License-Identifier: GPL-2.0
/*
 * nx769j-torch: the camera's flash of the RedMagic 9S Pro as an LED.
 *
 * leds-qcom-flash drives it, but the phone's device tree leaves the flash
 * controller of the PM8550 disabled. Loading this module applies an overlay
 * that enables it (overlay.dtso), for kernels built without patch 0033.
 *
 * The kernel then creates the device by itself, but under the platform bus:
 * it looks for a parent among the platform devices, and the PMIC is an SPMI
 * one. The driver takes its regmap from the parent, so the device is made
 * again under the PMIC, which is where its siblings (the GPIOs) are.
 * With the patch all is in place at boot and this changes nothing.
 */
#include <linux/module.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>

extern u8 __dtbo_overlay_begin[], __dtbo_overlay_end[];

/* The PMIC, through any other device on it; to be put by the caller */
static struct device *nx769j_torch_pmic(struct device_node *np)
{
	struct device_node *pmic = of_get_parent(np);
	struct platform_device *pdev;
	struct device *dev = NULL;

	for_each_available_child_of_node_scoped(pmic, child) {
		if (child == np)
			continue;
		pdev = of_find_device_by_node(child);
		if (!pdev)
			continue;
		if (pdev->dev.parent && pdev->dev.parent->of_node == pmic)
			dev = get_device(pdev->dev.parent);
		put_device(&pdev->dev);
		if (dev)
			break;
	}
	of_node_put(pmic);
	return dev;
}

static int __init nx769j_torch_init(void)
{
	struct platform_device *pdev;
	struct device_node *np;
	struct device *pmic;
	int id = 0;
	int err = 0;

	if (!of_machine_is_compatible("nubia,nx769j"))
		return -ENODEV;

	np = of_find_compatible_node(NULL, NULL, "qcom,pm8550-flash-led");
	if (!np)
		return -ENODEV;

	pmic = nx769j_torch_pmic(np);
	if (!pmic) {
		err = -EPROBE_DEFER;
		goto put_node;
	}

	if (!of_device_is_available(np)) {
		err = of_overlay_fdt_apply(__dtbo_overlay_begin,
					   __dtbo_overlay_end - __dtbo_overlay_begin,
					   &id, NULL);
		if (err) {
			pr_err("nx769j-torch: overlay failed: %d\n", err);
			of_overlay_remove(&id);
			goto put_pmic;
		}
	}

	pdev = of_find_device_by_node(np);
	if (pdev && pdev->dev.parent == pmic) {
		put_device(&pdev->dev);
		goto put_pmic;
	}
	if (pdev) {
		of_platform_device_destroy(&pdev->dev, NULL);
		put_device(&pdev->dev);
	}
	if (!of_platform_device_create(np, NULL, pmic)) {
		pr_err("nx769j-torch: no device for the flash\n");
		err = -ENODEV;
	}

put_pmic:
	put_device(pmic);
put_node:
	of_node_put(np);
	return err;
}
module_init(nx769j_torch_init);

/* No exit: the overlay stays until the next boot. */
MODULE_DESCRIPTION("RedMagic 9S Pro camera flash as a torch");
MODULE_LICENSE("GPL");
