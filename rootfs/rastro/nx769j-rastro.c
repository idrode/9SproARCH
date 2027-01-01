// SPDX-License-Identifier: GPL-2.0
/*
 * nx769j-rastro: what was the phone doing when it died asleep?
 *
 * The phone resets by itself in s2idle and nothing of it reaches the disk nor
 * the RAM. Six bytes of the PMIC do outlive the reset: the "alarm-log" that
 * stock Android keeps in PMK8550 SDAM 2 (0x7176), unused by this kernel. This
 * module writes there, all along a suspend:
 *
 *   0    0xa0 | phase (enum phase)
 *   1-2  the oldest device callback still running (hash of its name), or the
 *        wake-up interrupt in PH_IRQ
 *   3    flags (FL_*)
 *   4-5  the PMIC clock's seconds, low 16 bits
 *
 * and when loaded prints what the boot before left. It also prints which
 * interrupt ends each sleep.
 *
 * guard=1 (default) does what linux-perpetua 20a2d2b2e3 ("PCI: dwc: keep the
 * controller on when no link comes back at resume") does, without a new kernel:
 * if the Wi-Fi chip does not answer on resume, dw_pcie_resume_noirq() turns the
 * controller off, and the PCI core then reads its registers with the clocks
 * off, which hangs the bus. Here dw_pcie_wait_for_link() is made to say that
 * all is well in that one case, so that the controller stays on.
 */
#define pr_fmt(fmt) "nx769j-rastro: " fmt

#include <linux/kprobes.h>
#include <linux/math64.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>
#include <linux/regmap.h>
#include <linux/sched/clock.h>
#include <linux/spinlock.h>
#include <linux/suspend.h>
#include <linux/tracepoint.h>

#define LOG_REG		0x7176
#define RTC_REG		0x6148
#define MAGIC		0xa0

enum phase { PH_AWAKE, PH_DOWN, PH_ASLEEP, PH_IRQ, PH_UP };
static const char * const phases[] = {
	"awake", "going to sleep", "asleep, no wake-up seen",
	"woken by an interrupt, not resumed yet", "waking up",
};

#define FL_LINK_TRY	BIT(0)	/* waiting for the Wi-Fi chip's link on resume */
#define FL_LINK_OK	BIT(1)	/* it came back */
#define FL_LINK_ABSENT	BIT(2)	/* no device there: not fatal */
#define FL_LINK_TIMEOUT	BIT(3)	/* the fatal case; with guard, averted */
#define FL_PCIE_ERROR	BIT(4)	/* the controller's resume failed for good */

static bool guard = true;
module_param(guard, bool, 0644);
MODULE_PARM_DESC(guard, "keep the PCIe controller on if the Wi-Fi chip does not answer on resume");

static struct regmap *map;
static DEFINE_RAW_SPINLOCK(lock);
static bool busy;		/* between PM_SUSPEND_PREPARE and PM_POST_SUSPEND */
static enum phase phase;
static u8 flags;
static unsigned int wake_irq;
static u32 order;
static u64 spent;		/* what these notes cost in one suspend, ns */
/* device callbacks under way; they run in parallel */
static struct { struct device *dev; u32 order; u16 hash; } run[32];

static struct tracepoint *tp_start, *tp_end, *tp_sr;

static u16 name_hash(const char *s)
{
	u16 h = 5381;

	while (*s)
		h = h * 33 + (u8)*s++;
	return h;
}

/* With the lock held. The bus is the SPMI one: raw spinlock, polled, no sleep. */
static void note(void)
{
	u8 b[6] = {}, t[2] = {};
	u16 what = 0;
	u64 began = local_clock();
	int i, old = -1;

	if (phase == PH_IRQ) {
		what = wake_irq;
	} else {
		for (i = 0; i < ARRAY_SIZE(run); i++)
			if (run[i].dev && (old < 0 || (s32)(run[i].order - run[old].order) < 0))
				old = i;
		if (old >= 0)
			what = run[old].hash;
	}
	regmap_bulk_read(map, RTC_REG, t, sizeof(t));
	b[0] = MAGIC | phase;
	b[1] = what >> 8;
	b[2] = what;
	b[3] = flags;
	b[4] = t[1];
	b[5] = t[0];
	regmap_bulk_write(map, LOG_REG, b, sizeof(b));
	spent += local_clock() - began;
}

static void on_start(void *data, struct device *dev, const char *ops, int event)
{
	unsigned long fl;
	int i;

	if (!READ_ONCE(busy))
		return;
	raw_spin_lock_irqsave(&lock, fl);
	for (i = 0; i < ARRAY_SIZE(run); i++) {
		if (!run[i].dev) {
			run[i].dev = dev;
			run[i].order = ++order;
			run[i].hash = name_hash(dev_name(dev));
			break;
		}
	}
	note();
	raw_spin_unlock_irqrestore(&lock, fl);
}

static void on_end(void *data, struct device *dev, int error)
{
	unsigned long fl;
	int i;

	if (!READ_ONCE(busy))
		return;
	raw_spin_lock_irqsave(&lock, fl);
	for (i = 0; i < ARRAY_SIZE(run); i++) {
		if (run[i].dev == dev) {
			run[i].dev = NULL;
			note();
			break;
		}
	}
	raw_spin_unlock_irqrestore(&lock, fl);
}

static void on_sr(void *data, const char *action, int val, bool start)
{
	unsigned long fl;

	if (!READ_ONCE(busy) || strcmp(action, "machine_suspend"))
		return;
	raw_spin_lock_irqsave(&lock, fl);
	phase = start ? PH_ASLEEP : PH_UP;
	note();
	raw_spin_unlock_irqrestore(&lock, fl);
}

/* pm_system_irq_wakeup(unsigned int irq) */
static int on_irq(struct kprobe *p, struct pt_regs *regs)
{
	unsigned long fl;

	if (!READ_ONCE(busy))
		return 0;
	raw_spin_lock_irqsave(&lock, fl);
	if (phase == PH_ASLEEP) {
		wake_irq = regs_get_kernel_argument(regs, 0);
		phase = PH_IRQ;
		note();
	}
	raw_spin_unlock_irqrestore(&lock, fl);
	return 0;
}

static struct kprobe kp_irq = {
	.symbol_name = "pm_system_irq_wakeup",
	.pre_handler = on_irq,
};

static void flag(u8 f)
{
	unsigned long fl;

	raw_spin_lock_irqsave(&lock, fl);
	flags |= f;
	note();
	raw_spin_unlock_irqrestore(&lock, fl);
}

static struct task_struct *resuming;	/* inside dw_pcie_resume_noirq() */

static int resume_in(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	if (!READ_ONCE(busy))
		return 1;
	WRITE_ONCE(resuming, current);
	return 0;
}

static int resume_out(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	int ret = regs_return_value(regs);

	WRITE_ONCE(resuming, NULL);
	if (ret) {
		flag(FL_PCIE_ERROR);
		pr_err("the PCIe controller did not resume: %d\n", ret);
	}
	return 0;
}

static struct kretprobe krp_resume = {
	.kp.symbol_name = "dw_pcie_resume_noirq",
	.entry_handler = resume_in,
	.handler = resume_out,
	.maxactive = 4,
};

static int link_in(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	if (READ_ONCE(resuming) != current)
		return 1;
	flag(FL_LINK_TRY);
	return 0;
}

static int link_out(struct kretprobe_instance *ri, struct pt_regs *regs)
{
	int ret = regs_return_value(regs);

	if (!ret) {
		flag(FL_LINK_OK);
	} else if (ret != -ETIMEDOUT) {
		flag(FL_LINK_ABSENT);
	} else {
		flag(FL_LINK_TIMEOUT);
		if (guard) {
			regs_set_return_value(regs, 0);
			pr_err("the Wi-Fi chip did not answer on resume: the controller stays on (this used to hang the phone)\n");
		} else {
			pr_err("the Wi-Fi chip did not answer on resume, guard off\n");
		}
	}
	return 0;
}

static struct kretprobe krp_link = {
	.kp.symbol_name = "dw_pcie_wait_for_link",
	.entry_handler = link_in,
	.handler = link_out,
	.maxactive = 4,
};

static int on_pm(struct notifier_block *nb, unsigned long what, void *data)
{
	unsigned long fl;

	raw_spin_lock_irqsave(&lock, fl);
	switch (what) {
	case PM_SUSPEND_PREPARE:
		memset(run, 0, sizeof(run));
		flags = 0;
		wake_irq = 0;
		spent = 0;
		phase = PH_DOWN;
		note();
		WRITE_ONCE(busy, true);
		break;
	case PM_POST_SUSPEND:
		WRITE_ONCE(busy, false);
		memset(run, 0, sizeof(run));
		phase = PH_AWAKE;
		note();
		break;
	}
	raw_spin_unlock_irqrestore(&lock, fl);
	if (what == PM_POST_SUSPEND)
		pr_info("woken by interrupt %u, flags %02x, notes took %llu us\n", wake_irq, flags, div_u64(spent, 1000));
	return NOTIFY_DONE;
}

static struct notifier_block pm_nb = { .notifier_call = on_pm };

static void find_tp(struct tracepoint *tp, void *priv)
{
	if (!strcmp(tp->name, "device_pm_callback_start"))
		tp_start = tp;
	else if (!strcmp(tp->name, "device_pm_callback_end"))
		tp_end = tp;
	else if (!strcmp(tp->name, "suspend_resume"))
		tp_sr = tp;
}

static void tell_last(void)
{
	u8 b[6] = {};
	int ret = regmap_bulk_read(map, LOG_REG, b, sizeof(b));

	if (ret) {
		pr_warn("cannot read the last trace: %d\n", ret);
		return;
	}
	pr_info("left by the boot before: %6phN\n", b);
	if ((b[0] & 0xf0) == MAGIC && (b[0] & 0x0f) < ARRAY_SIZE(phases))
		pr_info("it was %s; %s %04x, flags %02x, PMIC clock ...%u\n",
			phases[b[0] & 0x0f],
			(b[0] & 0x0f) == PH_IRQ ? "interrupt" : "device",
			b[1] << 8 | b[2], b[3], b[4] << 8 | b[5]);
}

static int __init rastro_init(void)
{
	struct platform_device *pdev;
	struct device_node *np;
	unsigned long fl;
	int ret;

	if (!of_machine_is_compatible("nubia,nx769j"))
		return -ENODEV;
	np = of_find_compatible_node(NULL, NULL, "qcom,pmk8350-rtc");
	if (!np)
		return -ENODEV;
	pdev = of_find_device_by_node(np);
	of_node_put(np);
	if (!pdev)
		return -ENODEV;
	/* the RTC is a child of the PMIC; neither goes away on this phone */
	map = dev_get_regmap(pdev->dev.parent, NULL);
	platform_device_put(pdev);
	if (!map)
		return -ENODEV;

	for_each_kernel_tracepoint(find_tp, NULL);
	if (!tp_start || !tp_end || !tp_sr)
		return -ENOENT;

	tell_last();
	raw_spin_lock_irqsave(&lock, fl);
	phase = PH_AWAKE;
	note();
	raw_spin_unlock_irqrestore(&lock, fl);

	ret = register_kretprobe(&krp_resume);
	if (ret)
		return ret;
	ret = register_kretprobe(&krp_link);
	if (ret)
		goto no_link;
	ret = register_kprobe(&kp_irq);
	if (ret)
		goto no_irq;
	ret = tracepoint_probe_register(tp_start, on_start, NULL);
	if (ret)
		goto no_start;
	ret = tracepoint_probe_register(tp_end, on_end, NULL);
	if (ret)
		goto no_end;
	ret = tracepoint_probe_register(tp_sr, on_sr, NULL);
	if (ret)
		goto no_sr;
	ret = register_pm_notifier(&pm_nb);
	if (ret)
		goto no_pm;
	pr_info("on, guard %s\n", guard ? "on" : "off");
	return 0;

no_pm:
	tracepoint_probe_unregister(tp_sr, on_sr, NULL);
no_sr:
	tracepoint_probe_unregister(tp_end, on_end, NULL);
no_end:
	tracepoint_probe_unregister(tp_start, on_start, NULL);
no_start:
	tracepoint_synchronize_unregister();
	unregister_kprobe(&kp_irq);
no_irq:
	unregister_kretprobe(&krp_link);
no_link:
	unregister_kretprobe(&krp_resume);
	return ret;
}

static void __exit rastro_exit(void)
{
	unregister_pm_notifier(&pm_nb);
	tracepoint_probe_unregister(tp_sr, on_sr, NULL);
	tracepoint_probe_unregister(tp_end, on_end, NULL);
	tracepoint_probe_unregister(tp_start, on_start, NULL);
	tracepoint_synchronize_unregister();
	unregister_kprobe(&kp_irq);
	unregister_kretprobe(&krp_link);
	unregister_kretprobe(&krp_resume);
}

module_init(rastro_init);
module_exit(rastro_exit);
MODULE_DESCRIPTION("nx769j: a trace of suspend in the PMIC, and the PCIe resume guard");
MODULE_LICENSE("GPL");
