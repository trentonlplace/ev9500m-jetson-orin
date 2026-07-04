# Out-of-tree build for nv_ev9500m.ko
# Builds a modified copy of nv_imx219 with I2C reads/writes stubbed out so
# the driver can probe successfully without a real I2C sensor on the bus.
# Loaded with insmod only — never installed via modules_install / depmod.

KDIR ?= /lib/modules/$(shell uname -r)/build

# Bring in tegracam framework headers from the installed nvidia-oot package
NVOOT_INC := /usr/src/nvidia/nvidia-oot/include

ccflags-y += -I$(src)
ccflags-y += -I$(src)/include
ccflags-y += -I$(NVOOT_INC)
ccflags-y += -I$(NVOOT_INC)/uapi
ccflags-y += -I$(src)/include/nvidia
ccflags-y += -DCONFIG_OF=1

# The driver references "../platform/tegra/camera/camera_gpio.h" which we
# stage at include/platform-tegra-camera/. Provide a compatibility include
# via a search path:
ccflags-y += -I$(src)/include/platform-tegra-camera

obj-m += nv_ev9500m.o
obj-m += nvcsi_pol_test.o
obj-m += dt_patcher.o

# Resolve undefined symbols against the already-built tegra_camera module
KBUILD_EXTRA_SYMBOLS := /usr/src/nvidia/nvidia-oot/Module.symvers

all:
	$(MAKE) -C $(KDIR) M=$(PWD) modules

clean:
	$(MAKE) -C $(KDIR) M=$(PWD) clean
