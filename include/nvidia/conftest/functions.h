/* Linux 5.15 kernel feature gates */
#define NV_I2C_DRIVER_STRUCT_REMOVE_RETURN_TYPE_INT 1
/* probe() still takes the id argument in 5.15: do NOT define _WITHOUT_I2C_DEVICE_ID_ARG */
