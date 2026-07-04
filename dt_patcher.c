/*
 * dt_patcher.c — patch lane_polarity in the live DT for ev9500m mode0.
 *
 * Finds the sensor node by compatible string ("sony,ev9500m") rather than
 * hardcoded path, which is more robust if the overlay merges at a different
 * path than expected.  Also tries the full path as a fallback.
 *
 * Usage (after rebooting with the "99"-initialised DTBO):
 *   sudo insmod dt_patcher.ko polarity=9
 *   sudo insmod nv_ev9500m.ko
 *   # v4l2-ctl capture test
 *   sudo rmmod nv_ev9500m; sudo insmod dt_patcher.ko polarity=15; sudo insmod nv_ev9500m
 */
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/of.h>
#include <linux/slab.h>
#include <linux/string.h>

static int polarity = -1;
module_param(polarity, int, 0);
MODULE_PARM_DESC(polarity, "lane_polarity 0-31 to write; omit to just read current value");

static const char COMPAT[]     = "sony,ev9500m";
static const char NODE_PATH[]  = "/bus@0/i2c@3180000/ev9500m@1a/mode0";
static const char PROP_NAME[]  = "lane_polarity";

static struct device_node *find_mode0(void)
{
	struct device_node *sensor, *mode0;

	/* Preferred: find by compatible — works regardless of DT path */
	sensor = of_find_compatible_node(NULL, NULL, COMPAT);
	if (sensor) {
		pr_info("dt_patcher: found sensor via compatible '%s' at %pOF\n",
			COMPAT, sensor);
		mode0 = of_get_child_by_name(sensor, "mode0");
		of_node_put(sensor);
		if (mode0) {
			pr_info("dt_patcher: found mode0 at %pOF\n", mode0);
			return mode0;
		}
		pr_warn("dt_patcher: sensor found but no 'mode0' child\n");
	}

	/* Fallback: try full hardcoded path */
	mode0 = of_find_node_by_path(NODE_PATH);
	if (mode0) {
		pr_info("dt_patcher: found mode0 via path '%s'\n", NODE_PATH);
		return mode0;
	}

	pr_err("dt_patcher: node not found via compatible '%s' or path '%s'\n",
	       COMPAT, NODE_PATH);
	return NULL;
}

static int __init dt_patcher_init(void)
{
	struct device_node *np;
	struct property *prop;
	char val_str[8];
	int new_len;

	np = find_mode0();
	if (!np)
		return -ENODEV;

	prop = of_find_property(np, PROP_NAME, NULL);
	if (!prop) {
		pr_err("dt_patcher: property '%s' not found in mode0\n", PROP_NAME);
		of_node_put(np);
		return -ENOENT;
	}

	pr_info("dt_patcher: current %s = '%s' (length %d)\n",
		PROP_NAME, (char *)prop->value, prop->length);

	if (polarity < 0) {
		pr_info("dt_patcher: no polarity= given, read-only mode\n");
		of_node_put(np);
		return 0;
	}
	if (polarity > 31) {
		pr_err("dt_patcher: polarity %d out of range [0,31]\n", polarity);
		of_node_put(np);
		return -EINVAL;
	}

	snprintf(val_str, sizeof(val_str), "%d", polarity);
	new_len = strlen(val_str) + 1;

	if (new_len > prop->length) {
		pr_err("dt_patcher: new value '%s' (%d bytes) > buffer (%d bytes); rebuild DTBO with longer placeholder\n",
		       val_str, new_len, prop->length);
		of_node_put(np);
		return -ENOSPC;
	}

	memset(prop->value, 0, prop->length);
	memcpy(prop->value, val_str, new_len);
	pr_info("dt_patcher: %s updated to '%s'\n", PROP_NAME, val_str);

	of_node_put(np);
	return 0;
}

static void __exit dt_patcher_exit(void)
{
	pr_info("dt_patcher: unloaded\n");
}

module_init(dt_patcher_init);
module_exit(dt_patcher_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("Patch ev9500m lane_polarity in live DT for runtime testing");
