#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <ctype.h>
#include <errno.h>

#define MAX_LINE 1024
#define MAX_TOKENS 40

#define OPCODE_STP 0x0
#define OPCODE_EVP 0x1
#define OPCODE_EVB 0x2
#define OPCODE_RST 0x3
#define OPCODE_CCV 0x4
#define OPCODE_SMU 0x5

static int parse_int(const char *s, int min, int max, int *value)
{
    char *end;
    errno = 0;
    long v = strtol(s, &end, 0);

    if (s == end || *end != '\0' ||
        errno == ERANGE || v < min || v > max)
        return 0;

    *value = (int)v;
    return 1;
}

static int assemble_line(char *line, FILE *output)
{
    char *comment = strchr(line, '#');
    char *tokens[MAX_TOKENS];
    char *token;
    int count = 0;
    int address = 0, operand = 0;
    int data_count = 0, data_start = 0;
    int data_values[MAX_TOKENS];
    unsigned int opcode;
    uint16_t instruction;

    if (comment)
        *comment = '\0';

    for (char *p = line; *p; p++)
        if (*p == ',')
            *p = ' ';

    token = strtok(line, " \t\r\n");
    if (!token)
        return 1;

    for (char *p = token; *p; p++)
        *p = (char)toupper((unsigned char)*p);

    tokens[count++] = token;

    while ((token = strtok(NULL, " \t\r\n")) != NULL) {
        if (count >= MAX_TOKENS) {
            fprintf(stderr, "Too many operands\n");
            return 0;
        }
        tokens[count++] = token;
    }

    if (strcmp(tokens[0], "RST") == 0) {
        if (count != 1) {
            fprintf(stderr, "Usage: RST\n");
            return 0;
        }
        opcode = OPCODE_RST;
        data_start = 1;
    }
    else if (strcmp(tokens[0], "STP") == 0) {
        if (count < 3) {
            fprintf(stderr, "Usage: STP A, N, c0, ..., cN\n");
            return 0;
        }
        if (!parse_int(tokens[1], -8, 15, &address)) {
            fprintf(stderr, "A cannot be represented in the instruction: %s\n",
                    tokens[1]);
            return 0;
        }
        if (address < 0 || address > 7)
            fprintf(stderr, "Invalid PEA A value: %d\n", address);
        if (!parse_int(tokens[2], 0, 15, &operand)) {
            fprintf(stderr, "N cannot be represented in the instruction: %s\n",
                    tokens[2]);
            return 0;
        }
        if (operand > 10) {
            fprintf(stderr, "Invalid PEA N value: %d\n", operand);
        }

        opcode = OPCODE_STP;
        data_count = operand + 1;
        data_start = 3;
    }
    else if (strcmp(tokens[0], "EVP") == 0) {
        if (count != 3) {
            fprintf(stderr, "Usage: EVP A, x\n");
            return 0;
        }
        if (!parse_int(tokens[1], -8, 15, &address)) {
            fprintf(stderr, "A cannot be represented in the instruction: %s\n",
                    tokens[1]);
            return 0;
        }
        if (address < 0 || address > 7)
            fprintf(stderr, "Invalid PEA A value: %d\n", address);

        opcode = OPCODE_EVP;
        operand = 0;
        data_count = 1;
        data_start = 2;
    }
    else if (strcmp(tokens[0], "EVB") == 0) {
        if (count < 3) {
            fprintf(stderr, "Usage: EVB A, b, x1, ..., xb\n");
            return 0;
        }
        if (!parse_int(tokens[1], -8, 15, &address)) {
            fprintf(stderr, "A cannot be represented in the instruction: %s\n",
                    tokens[1]);
            return 0;
        }
        if (address < 0 || address > 7)
            fprintf(stderr, "Invalid PEA A value: %d\n", address);
        if (!parse_int(tokens[2], 0, 255, &operand)) {
            fprintf(stderr, "b cannot be represented in the instruction: %s\n",
                    tokens[2]);
            return 0;
        }
        if (operand > 31)
            fprintf(stderr, "Invalid PEA b value: %d\n", operand);

        opcode = OPCODE_EVB;
        data_count = operand;
        data_start = 3;
    }
    else if (strcmp(tokens[0], "CCV") == 0 ||
             strcmp(tokens[0], "SMU") == 0) {
        int is_ccv = strcmp(tokens[0], "CCV") == 0;

        if (count != 4) {
            fprintf(stderr, "Usage: %s A, %s, x\n", tokens[0],
                    is_ccv ? "I" : "s");
            return 0;
        }
        if (is_ccv) {
            if (!parse_int(tokens[1], 0, 7, &address)) {
                fprintf(stderr, "A must be in range 0..7: %s\n", tokens[1]);
                return 0;
            }
            if (!parse_int(tokens[2], 0, 11, &operand) && is_ccv) {
                fprintf(stderr, "%s must fit in 8 bits: %s\n",
                        "I", tokens[2]);
                return 0;
            }
        } else {
            if (!parse_int(tokens[1], -8, 15, &address)) {
                fprintf(stderr, "A cannot be represented in the instruction: %s\n",
                        tokens[1]);
                return 0;
            }
            if (address < 0 || address > 7)
                fprintf(stderr, "Invalid PEA+ A value: %d\n", address);
            if (!parse_int(tokens[2], -128, 127, &operand)) {
                fprintf(stderr, "s must be in range -128..127: %s\n",
                        tokens[2]);
                operand = 0;
				return 0;
            }
        }

        opcode = is_ccv ? OPCODE_CCV : OPCODE_SMU;
        data_count = 1;
        data_start = 3;
    }
    else {
        fprintf(stderr, "Unknown instruction: %s\n", tokens[0]);
        return 0;
    }

    if (count != data_start + data_count) {
        fprintf(stderr, "Incorrect number of values for %s\n",
                tokens[0]);
        return 0;
    }

    for (int i = 0; i < data_count; i++) {
        if (!parse_int(tokens[data_start + i],
                       -32768, 32767, &data_values[i])) {
            fprintf(stderr, "Invalid signed 16-bit value: %s\n",
                    tokens[data_start + i]);
            return 0;
        }
    }

    instruction = (uint16_t)(
        ((opcode & 0xF) << 12) |
        (((unsigned int)address & 0xF) << 8) |
        ((unsigned int)operand & 0xFF)
    );

    /* Instruction: one 16-bit word. */
    fprintf(output, "%04X\n", instruction);
        //fprintf(ctrl, "%d\n", instruction);

    /* Coefficients and x-values: one 16-bit word per line. */
    for (int i = 0; i < data_count; i++) {
        fprintf(output, "%04X\n",
                (unsigned int)(uint16_t)(int16_t)data_values[i]);
                //fprintf(data, "%x\n", (unsigned int)(uint16_t)(int16_t)value);
    }

    return 1;
}

static int assemble_line_c(char *line, FILE *ctrl, FILE *data)
{
    char *comment = strchr(line, '#');
    char *tokens[MAX_TOKENS];
    char *token;
    int count = 0;
    int address = 0, operand = 0;
    int data_count = 0, data_start = 0;
    unsigned int opcode;
    uint16_t instruction;

    if (comment)
        *comment = '\0';

    for (char *p = line; *p; p++)
        if (*p == ',')
            *p = ' ';

    token = strtok(line, " \t\r\n");
    if (!token)
        return 1;

    for (char *p = token; *p; p++)
        *p = (char)toupper((unsigned char)*p);

    tokens[count++] = token;

    while ((token = strtok(NULL, " \t\r\n")) != NULL) {
        if (count >= MAX_TOKENS) {
            fprintf(stderr, "Too many operands\n");
            return 0;
        }
        tokens[count++] = token;
    }

    if (strcmp(tokens[0], "RST") == 0) {
        if (count != 1) {
            fprintf(stderr, "Usage: RST\n");
            return 0;
        }
        opcode = OPCODE_RST;
                data_start = 1;
    }
    else if (strcmp(tokens[0], "STP") == 0) {
        if (count < 3 ||
            !parse_int(tokens[1], 0, 7, &address) ||
            !parse_int(tokens[2], 0, 10, &operand)) {
            fprintf(stderr, "Usage: STP A, N, c0, ..., cN\n");
            return 0;
        }

        opcode = OPCODE_STP;
        data_count = operand + 1;
        data_start = 3;
    }
    else if (strcmp(tokens[0], "EVP") == 0) {
        if (count != 3 ||
            !parse_int(tokens[1], 0, 7, &address)) {
            fprintf(stderr, "Usage: EVP A, x\n");
            return 0;
        }

        int x;
        if (!parse_int(tokens[2], -32768, 32767, &x)) {
            fprintf(stderr, "Invalid EVP argument: %s\n", tokens[2]);
            return 0;
        }

        opcode = OPCODE_EVP;
        operand = 0;
        data_count = 1;
        data_start = 2;
    }
    else if (strcmp(tokens[0], "EVB") == 0) {
        if (count < 3 ||
            !parse_int(tokens[1], 0, 7, &address) ||
            !parse_int(tokens[2], 0, 31, &operand)) {
            fprintf(stderr, "Usage: EVB A, b, x1, ..., xb\n");
            return 0;
        }

        opcode = OPCODE_EVB;
        data_count = operand;
        data_start = 3;
    }
    else if (strcmp(tokens[0], "CVV") == 0) {
        if (count != 4 ||
            !parse_int(tokens[1], 0, 7, &address) ||
            !parse_int(tokens[2], 0, 10, &operand)) {
            fprintf(stderr, "Usage: CVV A, index, value\n");
            return 0;
        }

        opcode = OPCODE_CCV;
        data_count = 1;
        data_start = 3;
    }
	else if (strcmp(tokens[0], "SMU") == 0){
		if (count != 4 ||
			!parse_int(tokens[1], 0, 7, &address) ||
			!parse_int(tokens[2], 0, 31, &operand)) {
			fprintf(stderr, "Usage: SMU A, scalar, value\n");
			return 0;
		}

		opcode = OPCODE_SMU;
		data_count = 1;
		data_start = 3;
	}
    else {
        fprintf(stderr, "Unknown instruction: %s\n", tokens[0]);
        return 0;
    }

    if (count != data_start + data_count) {
        fprintf(stderr, "Incorrect number of values for %s\n",
                tokens[0]);
        return 0;
    }

    instruction = (uint16_t)(
        (opcode << 12) |
        (address << 8) |
        operand
    );

    /* Instruction: one 16-bit word. */
   // fprintf(ctrl, "%04X\n", instruction);
        fprintf(ctrl, "%d\n", instruction);

    /* Coefficients and x-values: one 16-bit word per line. */
    for (int i = 0; i < data_count; i++) {
        int value;

        if (!parse_int(tokens[data_start + i],
                       -32768, 32767, &value)) {
            fprintf(stderr, "Invalid signed 16-bit value: %s\n",
                    tokens[data_start + i]);
            return 0;
        }

     //   fprintf(data, "%04X\n",
       //         (unsigned int)(uint16_t)(int16_t)value);
                fprintf(data, "%d\n", value);
    }

    return 1;
}

int assemble_code(FILE *input, FILE *output){
        // We asssume that these files were processed and work
    char line[MAX_LINE];
    int line_number = 0;
    int success = 1;

    while (fgets(line, sizeof(line), input)) {
        line_number++;

        if (!assemble_line(line, output)) {
            fprintf(stderr, "Error on line %d\n", line_number);
            //success = 0;
            //break;
        }
    }

    if (ferror(input)) {
        perror("Error reading input");
        success = 0;
    }

    fclose(input);
    fclose(output);

    if (!success) {
        //remove(argv[2]);
        return EXIT_FAILURE;
    }

    //printf("Assembly successful: %s\n", output);
    return EXIT_SUCCESS;
}

int assemble_code_c(FILE *input, FILE *ctrl, FILE *data){
        // We asssume that these files were processed and work
    char line[MAX_LINE];
    int line_number = 0;
    int success = 1;

    while (fgets(line, sizeof(line), input)) {
        line_number++;

        if (!assemble_line_c(line, ctrl, data)) {
            fprintf(stderr, "Error on line %d\n", line_number);
            success = 0;
            break;
        }
    }

    if (ferror(input)) {
        perror("Error reading input");
        success = 0;
    }

    fclose(input);
    fclose(ctrl);
        fclose(data);

    if (!success) {
        //remove(argv[2]);
        return EXIT_FAILURE;
    }

    //printf("Assembly successful: %s\n", output);
    return EXIT_SUCCESS;
}

/*
int main(int argc, char *argv[])
{
    if (argc != 3) {
        fprintf(stderr, "Usage: %s input.asm output.hex\n", argv[0]);
        return EXIT_FAILURE;
    }

    FILE *input = fopen(argv[1], "r");
    if (!input) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    FILE *output = fopen(argv[2], "w");
    if (!output) {
        perror(argv[2]);
        fclose(input);
        return EXIT_FAILURE;
    }

    char line[MAX_LINE];
    int line_number = 0;
    int success = 1;

    while (fgets(line, sizeof(line), input)) {
        line_number++;

        if (!assemble_line(line, output)) {
            fprintf(stderr, "Error on line %d\n", line_number);
            success = 0;
            break;
        }
    }

    if (ferror(input)) {
        perror("Error reading input");
        success = 0;
    }

    fclose(input);
    fclose(output);

    if (!success) {
        remove(argv[2]);
        return EXIT_FAILURE;
    }

    printf("Assembly successful: %s\n", argv[2]);
    return EXIT_SUCCESS;
}
*/
