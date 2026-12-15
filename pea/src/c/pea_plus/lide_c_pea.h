#ifndef LIDE_C_PEA_H
#define LIDE_C_PEA_H

#include "lide_c_actor.h"
#include "lide_c_fifo.h"

/*******************************************************************************
This Polynomial Evaluation Accelerator (PEA) actor consumes control instructions
and data tokens to compute polynomial evaluations. It operates using a core
FSM to fetch instructions, set parameters, and evaluate polynomials.
*******************************************************************************/

/* Actor modes */
#define LIDE_C_PEA_DECODE_INSTR    1
#define LIDE_C_PEA_STP_PROCESS     2
#define LIDE_C_PEA_EVP_PROCESS     3
#define LIDE_C_PEA_EVB_PROCESS     4
#define LIDE_C_PEA_RST_PROCESS     5
#define LIDE_C_PEA_CVV_PROCESS	   6
#define LIDE_C_PEA_SMU_PROCESS     7

/*******************************************************************************
TYPE DEFINITIONS
*******************************************************************************/

/* Structure and pointer types associated with the PEA object. */
struct _lide_c_pea_context_struct;
typedef struct _lide_c_pea_context_struct lide_c_pea_context_type;

/*******************************************************************************
INTERFACE FUNCTIONS
*******************************************************************************/

/*****************************************************************************
Construct function of the lide_c_pea actor.
*****************************************************************************/
lide_c_pea_context_type *lide_c_pea_new(
        lide_c_fifo_pointer ctrl,
        lide_c_fifo_pointer data,
        lide_c_fifo_pointer output,
        lide_c_fifo_pointer err);

/*****************************************************************************
Enable function of the lide_c_pea actor.
*****************************************************************************/
bool lide_c_pea_enable(lide_c_pea_context_type *context);

/*****************************************************************************
Invoke function of the lide_c_pea actor.
*****************************************************************************/
void lide_c_pea_invoke(lide_c_pea_context_type *context);

/*****************************************************************************
Terminate function of the lide_c_pea actor.
*****************************************************************************/
void lide_c_pea_terminate(lide_c_pea_context_type *context);

#endif
