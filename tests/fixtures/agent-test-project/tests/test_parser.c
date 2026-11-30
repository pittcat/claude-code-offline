#include "../src/parser.h"

#include <stdio.h>

static int expect_sum(const char *input, int expected) {
    int actual = 0;
    if (!parse_csv_sum(input, &actual)) {
        fprintf(stderr, "parse failed for %s\n", input);
        return 1;
    }
    if (actual != expected) {
        fprintf(stderr, "expected %s => %d, got %d\n", input, expected, actual);
        return 1;
    }
    return 0;
}

int main(void) {
    int failures = 0;
    failures += expect_sum("1", 1);
    failures += expect_sum("1,2,3", 6);
    failures += expect_sum("4, 5,6", 15);
    if (failures != 0) {
        return 1;
    }
    puts("all parser tests passed");
    return 0;
}
