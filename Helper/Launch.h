#include <launch.h>
#include <stdlib.h>
static inline int voiceListener(void) {
    int *fds = NULL;
    size_t count = 0;
    if (launch_activate_socket("Voice", &fds, &count) != 0) return -1;
    int result = count == 1 ? fds[0] : -1;
    free(fds);
    return result;
}
