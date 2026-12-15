#include "../../../../src/assembler/assembler_pea.h"
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <ctype.h>
#include <errno.h>

int main(int argc, char *argv[])
{
    if (argc != 4) {
        fprintf(stderr, "Usage: %s input.asm output.hex\n", argv[0]);
        return EXIT_FAILURE;
    }

    FILE *input = fopen(argv[1], "r");
    if (!input) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    FILE *ctrl = fopen(argv[2], "w");
    if (!ctrl) {
        perror(argv[2]);
        fclose(input);
        return EXIT_FAILURE;
    }
	FILE *data = fopen(argv[3], "w");
	if(!data){
		perror(argv[3]);
		fclose(input);
		fclose(ctrl);
		return EXIT_FAILURE;
	}

	assemble_code_c(input, ctrl, data);
}
