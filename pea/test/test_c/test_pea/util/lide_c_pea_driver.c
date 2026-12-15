/*******************************************************************************
@ddblock_begin copyright

Copyright (c) 1997-2023
Maryland DSPCAD Research Group, The University of Maryland at College Park

Permission is hereby granted, without written agreement and without
license or royalty fees, to use, copy, modify, and distribute this
software and its documentation for any purpose, provided that the above
copyright notice and the following two paragraphs appear in all copies
of this software.

IN NO EVENT SHALL THE UNIVERSITY OF MARYLAND BE LIABLE TO ANY PARTY
FOR DIRECT, INDIRECT, SPECIAL, INCIDENTAL, OR CONSEQUENTIAL DAMAGES
ARISING OUT OF THE USE OF THIS SOFTWARE AND ITS DOCUMENTATION, EVEN IF
THE UNIVERSITY OF MARYLAND HAS BEEN ADVISED OF THE POSSIBILITY OF
SUCH DAMAGE.

THE UNIVERSITY OF MARYLAND SPECIFICALLY DISCLAIMS ANY WARRANTIES,
INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE. THE SOFTWARE
PROVIDED HEREUNDER IS ON AN "AS IS" BASIS, AND THE UNIVERSITY OF
MARYLAND HAS NO OBLIGATION TO PROVIDE MAINTENANCE, SUPPORT, UPDATES,
ENHANCEMENTS, OR MODIFICATIONS.

@ddblock_end copyright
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
#define ACTOR_CTRLSOURCE 0
#define ACTOR_DATASOURCE 1
#define ACTOR_PEA 2
#define ACTOR_OUTPUT_SINK 3
#define ACTOR_ERR_SINK 4

/* The total number of actors in the application. */
#define ACTOR_COUNT 5

/* An enumeration of the actors in this application. */
#define FIFO_CTRL_SOURCE_PEA   0
#define FIFO_DATA_SOURCE_PEA   1
#define FIFO_OUTPUT_SINK_PEA     2
#define FIFO_ERR_SINK_PEA     3

/* The total number of edges in the application. */
#define FIFO_COUNT      4

/*
    Usage: lide_c_pea_driver.exe input_file output_file err_file out_file
*/
int main(int argc, char **argv) {
    char *input_file = NULL;
    //char *x_file = NULL;
    char *output_file = NULL;
    char *err_file = NULL;
	char *ctrl_file = "ctrl.txt";
	char *data_file = "data.txt";

	FILE *f_ctrl_file = fopen("ctrl.txt", "w");
	FILE *f_data_file = fopen("data.txt", "w");
	FILE *preprocess_file = fopen(argv[1], "r");
	char line[4];
	int x_to_read;
	while(fgets(line, sizeof(line), input)){
		int val;
		sscanf(str, "%d", &val);
		if(x_to_read == 0){
			if(val >= 0x3000){
			x_to_read = val % 16 + 1;
			}
			else if(val >= 0x2000){
			x_to_read = 1;
			}
			else if(val >= 0x1000){
			x_to_read = val % 32;
			}
			fprintf(f_ctrl_file, "%s\n", &line);
		}
		else{
			x_to_read = x_to_read - 1;
			fprintf(f_data_file, "%s\n", &line);
		}
	}
	fclose(f_ctrl_file);
	fclose(f_data_file);
	fclose(preprocess_file);


    lide_c_actor_context_type *actors[ACTOR_COUNT];

    /* Connectivity: fifo1: (m, product), fifo2: (x, product);
       fifo3: (y, product); fifo4: (product, out)
    */
    lide_c_fifo_pointer fifos[FIFO_COUNT];

    int token_size = 0;
    int i = 0;
    int arg_count = 5;

    /* actor descriptors (for diagnostic output) */
    char *descriptors[ACTOR_COUNT] = {"msource", "xsource", "ysource",
            "inner_product", "sink"};

    /* Check program usage. */
    if (argc != arg_count) {
        fprintf(stderr, "lide_c_inner_product_driver.exe error: arg count");
        exit(1);
    }

    /* Open the input and output file(s). */
    i = 1;
    input_file = argv[i++];
    x_file = argv[i++];
    output_file = argv[i++];
    err_file = argv[i++];

    /* Create the buffers. */
    token_size = sizeof(int);
    fifos[FIFO_CTRL_SOURCE_PEA] =
            lide_c_fifo_new(BUFFER_CAPACITY, token_size);
    fifos[FIFO_DATA_SOURCE_PEA] =
            lide_c_fifo_new(BUFFER_CAPACITY, token_size);
    fifos[FIFO_OUTPUT_SINK_PEA] =
            lide_c_fifo_new(BUFFER_CAPACITY, token_size);
    fifos[FIFO_ERR_SINK_PEA] =
            lide_c_fifo_new(BUFFER_CAPACITY, token_size);

    /* Create and connect the actors. */
    i = 0;
    actors[ACTOR_CTRL_SOURCE] = (lide_c_actor_context_type *)
            (lide_c_file_source_new(ctrl_file, fifos[FIFO_CTRL_SOURCE_PEA]));
    actors[ACTOR_DATA_SOURCE] = (lide_c_actor_context_type *)
            (lide_c_file_source_new(data_file, fifos[FIFO_DATA_SOURCE_PEA]));
    actors[ACTOR_PEA] = (lide_c_actor_context_type *)
            (lide_c_pea_new(fifos[FIFO_CTRL_SOURCE_PEA],
            fifos[FIFO_DATA_SOURCE_PEA], fifos[FIFO_OUTPUT_SINK_PEA],
            fifos[FIFO_ERR_SINK_PEA]));
    actors[ACTOR_OUTPUT_SINK] = (lide_c_actor_context_type *)
            (lide_c_file_sink_new(output_file, fifos[FIFO_OUTPUT_SINK_PEA]));
	actors[ACTOR_ERR_SINK] = (lide_c_actor_context_type *)
			(lide_c_file_sink_new(err_file, fifos[FIFO_ERR_SINK_PEA]));

    /* Execute the graph. */
    if (LIDE_C_INNER_PROD_SCHEDULER == LIDE_C_INNER_PROD_SCHED_BASIC) {
        lide_c_util_simple_scheduler(actors, ACTOR_COUNT, descriptors);
    }else if (LIDE_C_INNER_PROD_SCHEDULER == LIDE_C_INNER_PROD_SCHED_DIAG){
        lide_c_util_diag_scheduler(actors, ACTOR_COUNT, descriptors, fifos,
                FIFO_COUNT);
    }else{
        fprintf(stderr, "Invalid scheduler specified\n");
        exit(1);
    }

    /* Normal termination. */
    return 0;
}
