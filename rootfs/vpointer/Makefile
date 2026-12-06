nx769j-vpointer: nx769j-vpointer.c wlr-virtual-pointer-unstable-v1-client-protocol.h wlr-virtual-pointer-unstable-v1-protocol.c
	$(CC) -O2 -Wall -o $@ nx769j-vpointer.c wlr-virtual-pointer-unstable-v1-protocol.c -lwayland-client

wlr-virtual-pointer-unstable-v1-client-protocol.h: wlr-virtual-pointer-unstable-v1.xml
	wayland-scanner client-header $< $@

wlr-virtual-pointer-unstable-v1-protocol.c: wlr-virtual-pointer-unstable-v1.xml
	wayland-scanner private-code $< $@
