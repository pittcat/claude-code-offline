#include "parser.h"

#include <stdio.h>

int main(int argc, char **argv) {
    int result = 0;
    if (argc != 2 || !parse_csv_sum(argv[1], &result)) {
        fprintf(stderr, "usage: %s <csv-integers>\n", argv[0]);
        return 2;
    }
    printf("%d\n", result);
    return 0;
}
