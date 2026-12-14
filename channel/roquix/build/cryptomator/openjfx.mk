# Use GNU Make's built-in C and C++ rules for the Linux JavaFX backends.
native := modules/javafx.graphics/src/main/native
gtk := $(native)-glass/gtk
font := $(native)-font
es2 := $(native)-prism-es2
out := build/modules/javafx.graphics

libraries := glass glassgtk3 prism_common prism_sw prism_es2 decora_sse \
             javafx_font javafx_font_freetype javafx_font_pango javafx_iio
targets := $(libraries:%=$(out)/lib%.so)
all: $(targets)

CC := gcc
CFLAGS := -O2 -fPIC -fno-strict-aliasing
CXXFLAGS := $(CFLAGS)
CPPFLAGS = -I$(@D) -DLINUX -DNDEBUG -Ibuild/include -I$(JAVA_HOME)/include \
           -I$(JAVA_HOME)/include/linux

$(targets):
	$(CXX) -shared -o $@ $^ $(LDLIBS)

$(out)/libglass.so $(out)/libglassgtk3.so: CPPFLAGS += -DGTK_3_MIN_MINOR_VERSION=20 -DGTK_3_MIN_MICRO_VERSION=0
$(out)/libglass.so: $(gtk)/launcher.o
$(out)/libglass.so: LDLIBS := -lX11 -ldl
$(out)/libglassgtk3.so: $(patsubst %.cpp,%.o,$(wildcard $(gtk)/*.cpp)) \
                       $(filter-out $(gtk)/launcher.o,$(patsubst %.c,%.o,$(wildcard $(gtk)/*.c)))
$(out)/libglassgtk3.so: CPPFLAGS += -I$(gtk) -I$(gtk)/libpipewire/include -Wno-deprecated-declarations
gtk_packages := gtk+-3.0 gthread-2.0 xtst gio-unix-2.0
$(out)/libglassgtk3.so: CPPFLAGS += $(shell pkg-config --cflags $(gtk_packages))
$(out)/libglassgtk3.so: LDLIBS := $(shell pkg-config --libs $(gtk_packages))

$(out)/libprism_common.so $(out)/libprism_sw.so: CPPFLAGS += -DINLINE=inline
$(out)/libprism_common.so: $(patsubst %.c,%.o,$(wildcard $(native)-prism/*.c))
$(out)/libprism_sw.so: $(patsubst %.c,%.o,$(wildcard $(native)-prism-sw/*.c))
$(out)/libprism_es2.so: $(patsubst %.c,%.o,$(wildcard $(es2)/*.c $(es2)/x11/*.c))
$(out)/libprism_es2.so: CPPFLAGS += -I$(es2) -I$(es2)/x11
$(out)/libprism_es2.so: CPPFLAGS += $(shell pkg-config --cflags x11 xxf86vm gl)
$(out)/libprism_es2.so: LDLIBS := $(shell pkg-config --libs x11 xxf86vm gl)

$(out)/libdecora_sse.so: $(patsubst %.cc,%.o,$(wildcard $(native)-decora/*.cc) \
                         $(shell find build/shaders/jsl-decora -name '*.cc' | sort))
$(out)/libdecora_sse.so: CPPFLAGS += -I$(native)-decora
$(out)/libdecora_sse.so: CXXFLAGS += -ffast-math

$(out)/libjavafx_font.so: $(font)/fontpath.o $(font)/fontpath_linux.o
$(out)/libjavafx_font.so: CPPFLAGS += -DJFXFONT_PLUS
$(out)/libjavafx_font_freetype.so $(out)/libjavafx_font_pango.so: CPPFLAGS += -DJFXFONT_PLUS -D_ENABLE_PANGO
$(out)/libjavafx_font_freetype.so: $(font)/freetype.o
$(out)/libjavafx_font_freetype.so: CPPFLAGS += $(shell pkg-config --cflags freetype2)
$(out)/libjavafx_font_freetype.so: LDLIBS := $(shell pkg-config --libs freetype2)
$(out)/libjavafx_font_pango.so: $(font)/pango.o
$(out)/libjavafx_font_pango.so: CPPFLAGS += $(shell pkg-config --cflags pangoft2)
$(out)/libjavafx_font_pango.so: LDLIBS := $(shell pkg-config --libs pangoft2)
$(out)/libjavafx_iio.so: $(native)-iio/jpegloader.o
$(out)/libjavafx_iio.so: CPPFLAGS += $(shell pkg-config --cflags libjpeg)
$(out)/libjavafx_iio.so: LDLIBS := $(shell pkg-config --libs libjpeg)
