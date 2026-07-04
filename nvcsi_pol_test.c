// Quick diagnostic: read/write NVCSI PHY1 CIL A polarity swizzle register.
// For serial_b (port-index=1) on P3768+P3767, PHY1 handles CSI2+CSI3 = J21.
//
// NVCSI base = 0x15a00000
// PHY1 CIL A base = +0x020400 (from csi4_registers.h NVCSI_PHY_1_CILA_BASE)
// POLARITY_SWIZZLE offset = 0x58 (NVCSI_CIL_A_POLARITY_SWIZZLE_CTRL)
// → register at 0x15a20458
//
// Also try the alternate address 0x15a20058 (PHY1 base 0x15a20000 + 0x58)
// in case the PHY base offset is 0x020000 not 0x020400.
//
// Bit 4 = CLK polarity swap (by analogy with DT lane_polarity bit layout).
// Bits 3:0 = D0..D3 polarity swap.
// Set bit 4 to invert CLK polarity at the NVCSI receiver.
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/io.h>
#include <linux/init.h>
#include <linux/delay.h>

#define NVCSI_BASE      0x15a00000UL
#define NVCSI_SIZE      0x100000UL

/* two candidate offsets — both tested */
#define PHY1_CILA_OFF_A 0x020458UL   /* NVCSI_PHY_1_CILA_BASE(0x020400) + 0x58 */
#define PHY1_CILA_OFF_B 0x020058UL   /* alternate: PHY1 base 0x20000 + 0x58     */

/* same for CIL B: NVCSI_PHY_1_CILB_BASE = 0x020C00, POLARITY at +0xbc */
#define PHY1_CILB_OFF_A 0x020CBCUL   /* 0x020C00 + 0xbc */
#define PHY1_CILB_OFF_B 0x0200bcUL   /* alternate */

#define CLK_POL_BIT  (1U << 4)  /* bit 4 = CLK polarity in swizzle reg */

static void __iomem *nvcsi_base;

static int __init nvcsi_pol_init(void)
{
	u32 val_a, val_b;

	nvcsi_base = ioremap(NVCSI_BASE, NVCSI_SIZE);
	if (!nvcsi_base) {
		pr_err("nvcsi_pol: ioremap failed\n");
		return -ENOMEM;
	}

	val_a = readl(nvcsi_base + PHY1_CILA_OFF_A);
	val_b = readl(nvcsi_base + PHY1_CILA_OFF_B);

	pr_info("nvcsi_pol: CIL-A polarity @ 0x%08lx = 0x%08x\n",
		NVCSI_BASE + PHY1_CILA_OFF_A, val_a);
	pr_info("nvcsi_pol: CIL-A polarity @ 0x%08lx = 0x%08x\n",
		NVCSI_BASE + PHY1_CILA_OFF_B, val_b);

	/* Write CLK polarity swap into whichever address gave a non-FFFF value */
	if (val_a != 0xFFFFFFFF) {
		u32 new_val = val_a | CLK_POL_BIT;
		writel(new_val, nvcsi_base + PHY1_CILA_OFF_A);
		pr_info("nvcsi_pol: wrote 0x%08x to +0x%lx\n", new_val, PHY1_CILA_OFF_A);
		msleep(10);
		pr_info("nvcsi_pol: readback = 0x%08x\n",
			readl(nvcsi_base + PHY1_CILA_OFF_A));
	} else if (val_b != 0xFFFFFFFF) {
		u32 new_val = val_b | CLK_POL_BIT;
		writel(new_val, nvcsi_base + PHY1_CILA_OFF_B);
		pr_info("nvcsi_pol: wrote 0x%08x to +0x%lx\n", new_val, PHY1_CILA_OFF_B);
		msleep(10);
		pr_info("nvcsi_pol: readback = 0x%08x\n",
			readl(nvcsi_base + PHY1_CILA_OFF_B));
	} else {
		pr_warn("nvcsi_pol: both addresses return 0xFFFFFFFF — register is firewalled from kernel too\n");
	}

	iounmap(nvcsi_base);
	nvcsi_base = NULL;
	return 0;
}

static void __exit nvcsi_pol_exit(void)
{
	pr_info("nvcsi_pol: unloaded\n");
}

module_init(nvcsi_pol_init);
module_exit(nvcsi_pol_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("NVCSI PHY1 CIL-A polarity swizzle diagnostic");
