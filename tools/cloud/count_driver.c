// A Vulkan driver for counting only. It stands before the software driver and passes everything on but the drawing:
// no drawing program is built and nothing is drawn, so a computer without a card needs neither the memory nor the
// time. The engine counts draw calls and triangles itself, before it asks the driver, so its counts stay true.
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef void (*Call)(void);
typedef Call (*Lookup)(void *, const char *);

static const char *const SOFTWARE = "/opt/lavapipe/libvulkan_lvp.so";
// No real pipeline has an odd address.
static const uint64_t NOTHING = 1;
static void *driver;
static Lookup of_instance, of_card, of_device;
static void (*bind_pipeline)(void *, int32_t, uint64_t);
static void (*destroy_pipeline)(void *, uint64_t, const void *);

static void load(void) {
  if (driver) return;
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

static void draw(void) {}

static Call device_call(void *device, const char *name);

static Call replaced(const char *name, Call real) {
  if (!real) return real;
  if (!strcmp(name, "vkCreateGraphicsPipelines")) return (Call)create_pipelines;
  if (!strncmp(name, "vkCmdDraw", 9)) return draw;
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
