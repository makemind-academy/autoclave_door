/*
 * autoclave.c — a C stand-in for the controller of a dental clinic autoclave.
 *
 * There is no hardware in this sample. This program plays the controller,
 * the door lock and the chamber. "cycle" seals the door and sterilises at
 * 2.1 bar, 134 C; the pressure is held until "vent", after which it falls
 * 0.3 bar and the chamber cools 6 C per report. The controller itself keeps
 * the door locked until the chamber is at 0.0 bar and below 80 C; an "open"
 * before that is refused naming both. It reports every 0.3 s.
 *
 *   in:  cycle | vent | open | close
 *   out: {"event":"refused: door locked, chamber at 2.1 bar, 134 C (unlocks at 0.0 bar and below 80 C)"}
 *        {"bar":2.1,"c":134,"locked":true,"door":"closed","phase":"sterilising"}
 *
 * Build: cc -O2 -o autoclave autoclave.c
 */
#include <stdio.h>
#include <string.h>
#include <sys/select.h>

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    /* Unbuffered: a second command already sent must stay visible to select(). */
    setvbuf(stdin, NULL, _IONBF, 0);
    int tenths = 0, c = 22, locked = 0, open = 0;
    const char *phase = "idle";
    char line[32];
    for (;;) {
        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(0, &fds);
        struct timeval tv = { 0, 300000 };
        if (select(1, &fds, NULL, NULL, &tv) > 0) {
            if (!fgets(line, sizeof line, stdin)) return 0;
            if (strncmp(line, "cycle", 5) == 0) {
                if (open) {
                    printf("{\"event\":\"refused: close the door first\"}\n");
                } else if (strcmp(phase, "idle") != 0) {
                    printf("{\"event\":\"refused: a cycle is running\"}\n");
                } else {
                    tenths = 21;
                    c = 134;
                    locked = 1;
                    phase = "sterilising";
                    printf("{\"event\":\"sealed and locked · sterilising at 2.1 bar, 134 C\"}\n");
                }
            } else if (strncmp(line, "vent", 4) == 0) {
                if (strcmp(phase, "sterilising") == 0) {
                    phase = "venting";
                    printf("{\"event\":\"venting\"}\n");
                }
            } else if (strncmp(line, "open", 4) == 0) {
                if (locked) {
                    printf("{\"event\":\"refused: door locked, chamber at %d.%d bar, %d C (unlocks at 0.0 bar and below 80 C)\"}\n",
                           tenths / 10, tenths % 10, c);
                } else if (!open) {
                    open = 1;
                    printf("{\"event\":\"door opened\"}\n");
                }
            } else if (strncmp(line, "close", 5) == 0) {
                open = 0;
            }
        } else if (strcmp(phase, "venting") == 0) {
            tenths = tenths >= 3 ? tenths - 3 : 0;
            c -= 6;
            if (tenths == 0 && c < 80) {
                /* The lock opens only here, on the controller's own readings. */
                locked = 0;
                phase = "idle";
                printf("{\"event\":\"unlocked at 0.0 bar, %d C\"}\n", c);
            }
        }
        printf("{\"bar\":%d.%d,\"c\":%d,\"locked\":%s,\"door\":\"%s\",\"phase\":\"%s\"}\n",
               tenths / 10, tenths % 10, c, locked ? "true" : "false", open ? "open" : "closed", phase);
    }
}
