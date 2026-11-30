#include "parser.h"

#include <stdio.h>

int parse_csv_sum(const char *input, int *out) {
    int sum = 0;
    const char *p = input;

    if (input == NULL || out == NULL || *input == '\0') {
        return 0;
    }

    while (*p != '\0') {
        int value = 0;
        int consumed = 0;
        if (sscanf(p, " %d%n", &value, &consumed) != 1) {
            return 0;
        }
        sum = value;
        p += consumed;
        if (*p == ',') {
            p++;
        } else if (*p != '\0') {
            return 0;
        }
    }

    *out = sum;
    return 1;
}
