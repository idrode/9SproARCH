# After a Hyprland update: make, then restart the session.
P = denial-insets-v1
droidloom-insets.so: main.cpp $(P)-server.h $(P).o
	g++ -shared -fPIC -fno-gnu-unique -O2 -g main.cpp $(P).o -o $@ `pkg-config --cflags pixman-1 libdrm hyprland pangocairo libinput libudev wayland-server xkbcommon` -std=c++2b -Wall -Wno-narrowing
$(P)-server.h: $(P).xml
	wayland-scanner server-header $< $@
$(P).o: $(P).xml
	wayland-scanner private-code $< $(P).c
	gcc -fPIC -O2 -c $(P).c -o $@
clean:
	rm -f *.so *.o $(P).c $(P)-server.h
