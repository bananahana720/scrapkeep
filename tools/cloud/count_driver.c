// A Vulkan driver for counting only. It stands before the software driver and passes everything on but the drawing:
// no drawing program is built and nothing is drawn, so a computer without a card needs neither the memory nor the
// time. It counts what it is asked for, every pass and every copy, into the file that COUNT_DRAWN names: draws, then
// triangles, 64 bits each, growing. Every draw counts as a list of triangles, so the few lines and strips come out a
// little wrong. The engine's own count leaves out how many copies a batch has once its mesh has far levels.
#include <dlfcn.h>
#include <fcntl.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

typedef void (*Call)(void);
typedef Call (*Lookup)(void *, const char *);

static const char *const SOFTWARE = "/opt/lavapipe/libvulkan_lvp.so";
// No real pipeline has an odd address.
static const uint64_t NOTHING = 1;
static void *driver;
static Lookup of_instance, of_card, of_device;
static void (*bind_pipeline)(void *, int32_t, uint64_t);
static void (*destroy_pipeline)(void *, uint64_t, const void *);

static _Atomic uint64_t unread[2];
static _Atomic uint64_t *drawn = unread;

static void open_count(void) {
  const char *path = getenv("COUNT_DRAWN");
  if (!path) return;
  int file = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
  void *page = MAP_FAILED;
  if (file >= 0 && !ftruncate(file, sizeof unread))
    page = mmap(NULL, sizeof unread, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0);
  if (page == MAP_FAILED) {
    perror("ERROR: count_driver: COUNT_DRAWN");
    exit(3);
  }
  close(file);
  drawn = page;
}

static void load(void) {
  if (driver) return;
  open_count();
  driver = dlopen(SOFTWARE, RTLD_NOW | RTLD_LOCAL);
  if (!driver) {
    fprintf(stderr, "ERROR: count_driver: %s\n", dlerror());
    exit(3);
  }
  of_instance = (Lookup)dlsym(driver, "vk_icdGetInstanceProcAddr");
  of_card = (Lookup)dlsym(driver, "vk_icdGetPhysicalDeviceProcAddr");
}

static int32_t create_pipelines(void *device, uint64_t cache, uint32_t count, const void *infos,
                                const void *allocator, uint64_t *pipelines) {
  for (uint32_t i = 0; i < count; i++) pipelines[i] = NOTHING;
  return 0;
}

static void bind(void *commands, int32_t point, uint64_t pipeline) {
  if (pipeline != NOTHING) bind_pipeline(commands, point, pipeline);
}

static void destroy(void *device, uint64_t pipeline, const void *allocator) {
  if (pipeline != NOTHING) destroy_pipeline(device, pipeline, allocator);
}

static void count(uint32_t corners, uint32_t copies) {
  atomic_fetch_add(&drawn[0], 1);
  atomic_fetch_add(&drawn[1], (uint64_t)corners / 3 * copies);
}

static void draw(void *commands, uint32_t corners, uint32_t copies) { count(corners, copies); }

// How much an indirect draw asks for stands in the card's memory only, so it would be missing without a word.
static void draw_unknown(void) {
  fprintf(stderr, "ERROR: count_driver: an indirect draw can't be counted\n");
  exit(3);
}

static Call device_call(void *device, const char *name);

static Call replaced(const char *name, Call real) {
  if (!real) return real;
  if (!strcmp(name, "vkCreateGraphicsPipelines")) return (Call)create_pipelines;
  if (!strcmp(name, "vkCmdDraw") || !strcmp(name, "vkCmdDrawIndexed")) return (Call)draw;
  if (!strncmp(name, "vkCmdDraw", 9)) return draw_unknown;
  if (!strcmp(name, "vkCmdBindPipeline")) {
    bind_pipeline = (void (*)(void *, int32_t, uint64_t))real;
    return (Call)bind;
  }
  if (!strcmp(name, "vkDestroyPipeline")) {
    destroy_pipeline = (void (*)(void *, uint64_t, const void *))real;
    return (Call)destroy;
  }
  if (!strcmp(name, "vkGetDeviceProcAddr")) {
    of_device = (Lookup)real;
    return (Call)device_call;
  }
  return real;
}

static Call device_call(void *device, const char *name) {
  return replaced(name, of_device(device, name));
}

#define SEEN __attribute__((visibility("default")))

SEEN Call vk_icdGetInstanceProcAddr(void *instance, const char *name) {
  load();
  return replaced(name, of_instance(instance, name));
}

SEEN Call vk_icdGetPhysicalDeviceProcAddr(void *instance, const char *name) {
  load();
  return of_card(instance, name);
}

SEEN int32_t vk_icdNegotiateLoaderICDInterfaceVersion(uint32_t *version) {
  load();
  return ((int32_t(*)(uint32_t *))dlsym(driver, "vk_icdNegotiateLoaderICDInterfaceVersion"))(version);
}
