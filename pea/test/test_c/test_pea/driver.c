/*******************************************************************************
Polynomial Evaluation Accelerator (PEA) Driver
*******************************************************************************/
#include <stdio.h>
#include <stdlib.h>

#include "lide_c_fifo.h"
#include "lide_c_file_source.h"
#include "lide_c_file_sink.h"
#include "lide_c_pea.h"
#include "lide_c_util.h"

#define LIDE_C_PEA_SCHED_BASIC (0)
#define LIDE_C_PEA_SCHED_DIAG (1)
#define LIDE_C_PEA_SCHEDULER (LIDE_C_PEA_SCHED_BASIC)

#define BUFFER_CAPACITY 1024

/* An enumeration of the actors in this application. */
#define ACTOR_CTRL_SOURCE   0
#define ACTOR_DATA_SOURCE   1
#define ACTOR_PEA           2
#define ACTOR_RESULT_SINK   3
#define ACTOR_STATUS_SINK   4

/* The total number of actors in the application. */
#define ACTOR_COUNT 5

/* An enumeration of the FIFOs in this application. */
#define FIFO_CTRL_PEA       0
#define FIFO_DATA_PEA       1
#define FIFO_PEA_RESULT     2
#define FIFO_PEA_STATUS     3

/* The total number of FIFOs in the application. */
#define FIFO_COUNT 4

/*
    Usage: lide_c_pea_driver.exe ctrl_file data_file result_file status_file
*/
int main(int argc, char **argv) {
    char *ctrl_file = NULL;
    char *data_file = NULL;
    char *result_file = NULL;
    char *status_file = NULL;
	//char *asm_file = NULL;
	
    lide_c_actor_context_type *actors[ACTOR_COUNT];
    lide_c_fifo_pointer fifos[FIFO_COUNT];

    int token_size = 0;
    int i = 0;
    int arg_count = 5;

    /* Actor descriptors (for diagnostic output) */
    char *descriptors[ACTOR_COUNT] = {"ctrl_source", "data_source",
                                      "pea", "result_sink", "status_sink"};

    /* Check program usage. */
    if (argc != arg_count) {
        fprintf(stderr, "Usage: lide_c_pea_driver.exe <ctrl_in> <data_in> <result_out> <status_out>\n");
        exit(1);
    }

    /* Open the input and output file(s). */
    i = 1;
    ctrl_file = argv[i++];
    data_file = argv[i++];
    result_file = argv[i++];
    status_file = argv[i++];
	//asm_file = argv[i++];

	/*FILE *asm_f = fopen(asm_file, "r");

   	char line[MAX_LINE];
    int line_number = 0;
    int success = 1;

    while (fgets(line, sizeof(line), asm_f)) {
        line_number++;

        if (!assemble_line(line, output)) {
            fprintf(stderr, "Error on line %d\n", line_number);
            success = 0;
            break;
        }
    }*/
	

    /* Create the buffers. */
    token_size = sizeof(int);
    fifos[FIFO_CTRL_PEA] = lide_c_fifo_new(BUFFER_CAPACITY, token_size);
    fifos[FIFO_DATA_PEA] = lide_c_fifo_new(BUFFER_CAPACITY, token_size);
    fifos[FIFO_PEA_RESULT] = lide_c_fifo_new(BUFFER_CAPACITY, token_size);
    fifos[FIFO_PEA_STATUS] = lide_c_fifo_new(BUFFER_CAPACITY, token_size);

    /* Create and connect the actors. */
    actors[ACTOR_CTRL_SOURCE] = (lide_c_actor_context_type *)
            (lide_c_file_source_new(ctrl_file, fifos[FIFO_CTRL_PEA]));

    actors[ACTOR_DATA_SOURCE] = (lide_c_actor_context_type *)
            (lide_c_file_source_new(data_file, fifos[FIFO_DATA_PEA]));

    actors[ACTOR_PEA] = (lide_c_actor_context_type *)
            (lide_c_pea_new(fifos[FIFO_CTRL_PEA], fifos[FIFO_DATA_PEA],
                            fifos[FIFO_PEA_RESULT], fifos[FIFO_PEA_STATUS]));

    actors[ACTOR_RESULT_SINK] = (lide_c_actor_context_type *)
            (lide_c_file_sink_new(result_file, fifos[FIFO_PEA_RESULT]));

    actors[ACTOR_STATUS_SINK] = (lide_c_actor_context_type *)
            (lide_c_file_sink_new(status_file, fifos[FIFO_PEA_STATUS]));

    /* Execute the graph. */
    if (LIDE_C_PEA_SCHEDULER == LIDE_C_PEA_SCHED_BASIC) {
        lide_c_util_simple_scheduler(actors, ACTOR_COUNT, descriptors);
    } else if (LIDE_C_PEA_SCHEDULER == LIDE_C_PEA_SCHED_DIAG) {
        lide_c_util_diag_scheduler(actors, ACTOR_COUNT, descriptors, fifos, FIFO_COUNT);
    } else {
        fprintf(stderr, "Invalid scheduler specified\n");
        exit(1);
    }

    /* Normal termination. */
    return 0;
}
