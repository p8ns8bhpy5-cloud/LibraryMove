include AxsLibraryMoveBuild.mk
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AxsLibraryMove
AxsLibraryMove_FILES = $(wildcard Hooks/*.xm Sources/*.m)
AxsLibraryMove_CFLAGS = -fobjc-arc -I./Sources \
                  -Wno-unused-function -Wno-unused-variable \
                  -Wno-unused-parameter -Wno-unused-value
AxsLibraryMove_FRAMEWORKS = UIKit Foundation CoreFoundation
# NathanLR + ElleKit 进程内只有 libellekit，不保证导出 MSHookMessageEx。
# Logos internal generator：%hook 由 method_setImplementation 纯 runtime 替换，
# 不链 CydiaSubstrate/libellekit；未定义符号运行时由注入环境解析。
AxsLibraryMove_LOGOS_DEFAULT_GENERATOR = internal
AxsLibraryMove_LDFLAGS = -undefined dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
