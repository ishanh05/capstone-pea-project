#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <ctype.h>
#include <errno.h>

int assemble_code(FILE *input, FILE *output);
int assemble_code_c(FILE *input, FILE *ctrl, FILE *data);
