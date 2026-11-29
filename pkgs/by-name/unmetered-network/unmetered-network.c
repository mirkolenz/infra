// Exits successfully if the network is usable and macOS deems it neither expensive nor constrained.
#include <Network/Network.h>
#include <dispatch/dispatch.h>
#include <stdbool.h>
#include <stdlib.h>

int main(void) {
  nw_path_monitor_t monitor = nw_path_monitor_create();
  nw_path_monitor_set_queue(monitor, dispatch_get_main_queue());
  // called with the current path as soon as the monitor starts
  nw_path_monitor_set_update_handler(monitor, ^(nw_path_t path) {
    bool unmetered = nw_path_get_status(path) == nw_path_status_satisfied &&
                     !nw_path_is_expensive(path) && !nw_path_is_constrained(path);
    exit(unmetered ? EXIT_SUCCESS : EXIT_FAILURE);
  });
  nw_path_monitor_start(monitor);
  dispatch_main();
}
