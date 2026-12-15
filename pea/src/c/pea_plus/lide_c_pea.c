#include <stdio.h>
#include <stdlib.h>
#include <math.h>

#include "lide_c_fifo.h"
#include "lide_c_pea.h"
#include "lide_c_util.h"

/*******************************************************************************
INNER PRODUCT STRUCTURE DEFINITION
*******************************************************************************/

struct _lide_c_pea_context_struct {
#include "lide_c_actor_context_type_common.h"

    /* Vector length variable. */
    int vectors[8][11];
    int cv_valid[8]; /* Tracks if vector has been initialized */
    int arg[2];

    /* Input ports. */
    lide_c_fifo_pointer ctrl;
    lide_c_fifo_pointer data;

    /* Output port. */
    lide_c_fifo_pointer output;
    lide_c_fifo_pointer err;
};

/*******************************************************************************
IMPLEMENTATIONS OF INTERFACE FUNCTIONS.
*******************************************************************************/

lide_c_pea_context_type *lide_c_pea_new(
        lide_c_fifo_pointer ctrl,
        lide_c_fifo_pointer data,
        lide_c_fifo_pointer output,
        lide_c_fifo_pointer err) {

    lide_c_pea_context_type *context = NULL;

    context = lide_c_util_malloc(sizeof(lide_c_pea_context_type));
    context->mode = LIDE_C_PEA_DECODE_INSTR;
    context->enable = (lide_c_actor_enable_function_type)lide_c_pea_enable;
    context->invoke = (lide_c_actor_invoke_function_type)lide_c_pea_invoke;

    int x = 0;
    for (int y = 0; y < 8; y++){
        context->cv_valid[y] = 0; /* Default to uninitialized */
        for(x = 0; x < 11; x++){
            context->vectors[y][x] = 0;
        }
    }
    context->arg[0] = 0;
    context->arg[1] = 1;
    context->ctrl = ctrl;
    context->data = data;
    context->output = output;
    context->err = err;
    return context;
}

bool lide_c_pea_enable(lide_c_pea_context_type *context) {
    bool result = false;

    switch (context->mode) {
        case LIDE_C_PEA_STP_PROCESS:
            result = (lide_c_fifo_population(context->data) >= context->arg[1] + 1) &&
                     (lide_c_fifo_population(context->output) < lide_c_fifo_capacity(context->output)) &&
                     (lide_c_fifo_population(context->err) < lide_c_fifo_capacity(context->err));
            break;
        case LIDE_C_PEA_DECODE_INSTR:
            result = lide_c_fifo_population(context->ctrl) >= 1;
            break;
        case LIDE_C_PEA_EVP_PROCESS:
            result = (lide_c_fifo_population(context->data) >= 1) &&
                     (lide_c_fifo_population(context->output) < lide_c_fifo_capacity(context->output)) &&
                     (lide_c_fifo_population(context->err) < lide_c_fifo_capacity(context->err));
            break;
        case LIDE_C_PEA_EVB_PROCESS:
            result = (lide_c_fifo_population(context->data) >= context->arg[1]) &&
                     ((lide_c_fifo_capacity(context->output) - lide_c_fifo_population(context->output)) >= context->arg[1]) &&
                     (lide_c_fifo_population(context->err) < lide_c_fifo_capacity(context->err));
            break;
        case LIDE_C_PEA_RST_PROCESS:
            result = (lide_c_fifo_population(context->output) < lide_c_fifo_capacity(context->output)) &&
                     (lide_c_fifo_population(context->err) < lide_c_fifo_capacity(context->err));
            break;
		case LIDE_C_PEA_SMU_PROCESS:
			result = (lide_c_fifo_population(context->data) >= 1) &&
					 (lide_c_fifo_population(context->output) < lide_c_fifo_capacity(context->output)) &&
					 (lide_c_fifo_population(context->err) < lide_c_fifo_capacity(context->err));
			break;
        case LIDE_C_PEA_CVV_PROCESS:
            result = (lide_c_fifo_population(context->data) >= 1);
            
			break;
        default:
            result = false;
            break;
    }
    return result;
}

void lide_c_pea_invoke(lide_c_pea_context_type *context) {
    int i = 0;
    int y = 0;
    int sum = 0;
    int data_value = 0;
    int ctrl_msg;
    int status_code = 0;
        printf("Context Mode: %d, Arg1: %d, Arg2: %d\n", context->mode, context->arg[0], context->arg[1]);
    switch (context->mode) {
        case LIDE_C_PEA_DECODE_INSTR:
            lide_c_fifo_read(context->ctrl, &ctrl_msg);
                        printf("CTRL: %x\n", ctrl_msg);
            context->mode = ((ctrl_msg >> 12) & 0x0F) + 2;
            context->arg[0] = (ctrl_msg >> 8) & 0x0F;
            context->arg[1] = ctrl_msg & 0x00FF;
                        break;

        case LIDE_C_PEA_STP_PROCESS:
            if (context->arg[0] <= 7) {
                for(i = 0; i < 11; i++){
                    context->vectors[context->arg[0]][i] = 0;
                }
                for(i = 0; i < context->arg[1] + 1; i++){
                    lide_c_fifo_read(context->data, &(data_value));
                    context->vectors[context->arg[0]][i] = data_value;
                                        printf("Loaded %d at %d in vector %d\n", data_value, i, context->arg[0]);
                }
                context->cv_valid[context->arg[0]] = 1; /* Mark valid */
            } else {
                /* Consume tokens anyway to prevent a hardware stall */
                for(i = 0; i < context->arg[1]; i++){
                    lide_c_fifo_read(context->data, &(data_value));
                }
                                // Wouldn't this raise an error code here?
            }
            context->mode = LIDE_C_PEA_DECODE_INSTR;
            break;

        case LIDE_C_PEA_EVP_PROCESS:
            lide_c_fifo_read(context->data, &(data_value));

            if (context->arg[0] > 7 || context->cv_valid[context->arg[0]] == 0) {
                sum = 0;         /* Default 0 per specification */
                status_code = 1; /* Error flag */
            } else {
                sum = 0;
                for(i = 0; i < 11; i++){
                    sum = sum + context->vectors[context->arg[0]][i] * (int)pow(data_value, i);
                                        printf("New Sum: %d, Added Value: %d * %d^%d\n", sum, context->vectors[context->arg[0]][i], data_value, i);
                }
                status_code = 0; /* Success flag */
            }

            /* Strict 1-to-1 output ratio */
            lide_c_fifo_write(context->output, &sum);
            lide_c_fifo_write(context->err, &status_code);
            context->mode = LIDE_C_PEA_DECODE_INSTR;
            break;

        case LIDE_C_PEA_EVB_PROCESS:
            for(y = 0; y < context->arg[1]; y++){
                lide_c_fifo_read(context->data, &(data_value));

                if (context->arg[0] > 7 || context->cv_valid[context->arg[0]] == 0) {
                    sum = 0;
                    status_code = 1;
                } else {
                    sum = 0;
                    for(i = 0; i < 11; i++){
                        sum = sum + context->vectors[context->arg[0]][i] * (int)pow(data_value, i);
                                                printf("New Sum: %d, Added Value: %d * %d^%d\n", sum, context->vectors[context->arg[0]][i], data_value, i);
                    }
                    status_code = 0;
                }

                lide_c_fifo_write(context->output, &sum);
                lide_c_fifo_write(context->err, &status_code);
            }
            context->mode = LIDE_C_PEA_DECODE_INSTR;
            break;

        case LIDE_C_PEA_RST_PROCESS:
            context->arg[0] = 0;
            context->arg[1] = 0;
            for(y = 0; y < 8; y++){
                context->cv_valid[y] = 0; /* Mark uninitialized */
                for(i = 0; i < 11; i++){
                    context->vectors[y][i] = 0;
                }
            }
            context->mode = LIDE_C_PEA_DECODE_INSTR;
            break;
		case LIDE_C_PEA_SMU_PROCESS:
		
			lide_c_fifo_read(context->data, &(data_value));

            if (context->arg[0] > 7 || context->cv_valid[context->arg[0]] == 0) {
                sum = 0;         /* Default 0 per specification */
                status_code = 1; /* Error flag */
            } else {
                sum = 0;
                for(i = 0; i < 11; i++){
                    sum = sum + context->vectors[context->arg[0]][i] * (int)pow(data_value, i);
                                        printf("New Sum: %d, Added Value: %d * %d^%d\n", sum, context->vectors[context->arg[0]][i], data_value, i);
                }
                status_code = 0; /* Success flag */
            }
			sum = sum * context->arg[1];
			printf("New sum: %d\n", sum);
			if(sum >= (2^32)){
				status_code = 75;
				sum = 0;
			}

            /* Strict 1-to-1 output ratio */
            lide_c_fifo_write(context->output, &sum);
            lide_c_fifo_write(context->err, &status_code);	
			context->mode = LIDE_C_PEA_DECODE_INSTR;
			break;
        case LIDE_C_PEA_CVV_PROCESS:
            lide_c_fifo_read(context->data, &data_value);
            
            /* Verify valid address, valid index, and that the vector is initialized */
            if (context->arg[0] <= 7 && context->arg[1] <= 10 && context->cv_valid[context->arg[0]] == 1) {
                context->vectors[context->arg[0]][context->arg[1]] = data_value;
                printf("Changed vector %d index %d to %d\n", context->arg[0], context->arg[1], data_value);
            } else {
                printf("CVV Error: Invalid address, index, or uninitialized vector.\n");
            }
            
            context->mode = LIDE_C_PEA_DECODE_INSTR;
            break;
        default:
            context->mode = LIDE_C_PEA_DECODE_INSTR;
            break;
    }
    return;
}

void lide_c_pea_terminate(lide_c_pea_context_type *context) {
    free(context);
}
