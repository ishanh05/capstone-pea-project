Polynomial Evaluation Accelerator Project Report

Executive Summary

The goal of this project was to develop three Polynomial Evaluation Accelerators (PEAs) and to evaluate the performance tradeoffs between design choices made across different implementations. Of the three designs, two were to be implemented in Verilog, where the relationship between speed of computation and hardware resources used was to be analyzed. To achieve this goal, each implementation was created independently by a different member of the group. Differing evaluation methods were chosen purposefully as they are the most important part of the accelerator.

The evaluation methods considered were:

Direct method

Horner's method

Newton Form evaluation

Estrin's Scheme

Of these four evaluation methods, we chose to implement the Direct method in the C design, Estrin's for the first Verilog design, and Horner's for the second Verilog design. Newton Form evaluation was discarded because it required extra information. The method requires nodes which are subtracted from the input values; we felt this was unnecessary work for our PEA. The designs will be tested rigorously with custom test benches and suites checking expected behavior, edge cases, and errors. We will ensure that test behavior across all implementations is consistent. Furthermore, the Verilog designs will be synthesized to evaluate performance; synthesis also serves as another layer of testing and validation, as if the Verilog modules fail to synthesize, we know there is a problem with the RTL.

The key results of the project are that Horner's method for evaluation of polynomials when implemented in hardware uses less area than Estrin's scheme, but takes longer to execute. Design 2 trades timing performance for area efficiency, while Design 1 uses more hardware for faster computation. Additionally, in terms of complexity, the C implementation is the least complex with only one file and one top-level finite state machine. The core functional dataflow is much simpler and easier to follow.

Goals and Design Overview

Our overall goal is to create an actor that can run computations based on instructions and values given to it. With PEA, we had to implement the following instructions:

STP: Read in values and save them as a vector at a specified index.

EVP: Evaluate a vector at a specified index with a given input.

EVB: Evaluate a vector at a specified index with a user-given number of inputs.

RST: Reset the actor to its initial state.

The goals and specifications did not change over time except for the definition of RST, which the team only agreed upon later in the project.

  [ CTRL ] ──┐
             ├──> [   PEA   ] ──> [ OUTPUT ]
  [ DATA ] ──┘         │
                       └────────> [  ERR   ]


Figure 1: Design Overview Block Diagram

Figure 1 shows us the general overview of our block diagram, which we then expanded on to include our enable and invoke actors, as well as our lower-level FSMs.

  CTRL INPUT BUFFER ────┐
  (instructions/opcodes)│
                        ├──> [ ENABLE ] <───────────────────────────┐
  DATA INPUT BUFFER ────┤         │                                 │
  (x values)            │         v                                 │
                        │    ┌─────────────────────────────────┐    │
                        ├──> │ invoke FSM 1                    │ ───┼──> RESULT OUTPUT BUFFER f(x)
                        │    │ States:                         │    │
                        │    │  - IDLE                         │    └──> STATUS OUTPUT BUFFER (error outputs)
                        │    │  - FIRING_START                 │
                        │    │  - FIRING_WAIT                  │
                        │    │                                 │
                        │    │  ┌───────────────────────────┐  │
                        │    │  │ firing_state FSM 2        │  │
                        │    │  │ States:                   │  │
                        │    │  │  - STP (Mode ONE)         │  │
                        │    │  │  - EVP (Mode TWO)         │  │
                        │    │  │  - EVB (Mode THREE)       │  │
                        │    │  │  - RST (Mode FOUR)        │  │
                        │    │  │  - CCV (Mode FIVE)        │  │
                        │    │  │  - SMU (Mode SIX)         │  │
                        │    │  │  - SETUP/FETCH (Mode SEVEN│  │
                        │    │  │                           │  │
                        │    │  │  [ EVAL_POLY FSM 3 ]      │  │
                        │    │  │  [ STORE_POLY FSM 3 ]     │  │
                        │    │  └───────────────────────────┘  │
                        │    └─────────────────────────────────┘


Figure 2: Key Subsystems Block Diagram

Looking at Figure 2, we can see the enable module is responsible for ensuring the PEA actor has the required tokens to perform its operation. Once the conditions are met, it sends an enable signal to the invoke FSM 1. This FSM is either waiting for the enable signal in the IDLE state or waiting for the PEA actor to complete its firing in the FIRING_WAIT state. While in the FIRING_WAIT state, the second FSM, FIRING_STATE, is deciding which command to run. If the command is one of STP, EVP, EVB, or our additional PEA+ command SMU, it will start the third-level FSM; otherwise, it will complete the other commands in the FSM 2 itself.

Some of the basic challenges to be addressed are the communication between these subsystems, ensuring information is propagated up and down the FSM chain correctly. Another challenge was designing the systems to be as time- and area-efficient as possible.

Realistic Constraints

We wanted to establish constraints on our models so we all had a clear understanding of what objectives we needed to achieve, and how we were achieving them. We started by outlining how our model would connect with other actors: communication ports. We limited our output ports to a computational output (named "output" or "result") and another for outputting model status (named "err" or "status"). These ports produce values concurrently with each other. We limited our input ports to "control" and "data", where instructions are fed into the control port, while numerical values for computation are fed into the "data" port. Other limiting constraints are listed below:

To allow external programs to interface with our model, we have enable and invoke modules. In the LIDE-C implementation, these are represented as functions.

We also wanted the LIDE-C implementation of our actor to closely resemble our LIDE-V counterparts on an abstract level.

The Verilog language limited some of our implementation ideas; we are unable to pass in a packed array as an input port.

Testing our implementations should cover not just general use cases, but edge cases too. These edge cases include how our actors handle errors and resets. Tests should also not output different answers on a different implementation.

The LIDE model-based design was a constraint that required all operations to be scheduled over multiple cycles when computations could have been continuously assigned.

Engineering Standards

We followed Lightweight Dataflow (LIDE) Programming standards, which are designed for implementing model-based designs into systems. These models include synchronous and dynamic dataflow ports, alongside separate modes for different types of operations. Various structs and pointers were implemented in the software PEA. C, as a language, has defined overflow behavior. However, our inputs and outputs were not declared as int32_t or int16_t. Thus, overflow was not an issue for compilation and was left undefined as the project definition required. We also followed the standard of implementing ADTs. ADTs are abstract data types, which define functions and values that are independent of an implementation [9]. To follow this, we defined the PEA ADT in .h files, while the code was in a corresponding .c file.

For the hardware component of this project, we developed it using conventional Verilog standards. Subsystems have their own modules and connection ports. All parts are synthesizable so their area and timing performance can be analyzed. Blocking and nonblocking statements are used where appropriate to avoid race conditions and unintended latches. For the FSMs, the traditional localparam was used to make the states human-readable. Testbenches used $finish, $display, and $fscan to properly read and write input and output. UVM was initially considered for verifying the PEA. However, while this would have been a useful and fun experience, due to time constraints this was not implemented.

When considering the general design of our Verilog implementations of PEA and PEA+, we generally followed the "Integration of Lightweight Dataflow with the Verilog HDL", or LIDE-V. The LIDE-V model of actor programming consists of an actor invoke and actor enable module, which are present in both designs. They both follow the required ports for the invoke module, with Design 1 having an additional, nonstandard port. The enable module acts as a gatekeeper for the actor. It only allows firing from the invoke module when there are enough input tokens and enough free output space for the current mode to run cleanly. The invoke module, given an ok from the enable module, will carry out the rest of the operations: reading the tokens, computations, and outputs. In our design, the invoke module also contains two levels of submodules, which allow for more complex operations.

Broader Considerations

Designing this project has given us experience in programming with a Lightweight Dataflow mindset. This modular, productive dataflow can be impactful in terms of safety. In time-critical tasks, there may not be enough time to implement a task. Having a completed implementation that is designed around being "plug-n-play" can speed up production of a product. Such products could be beneficial to the general public, such as a medical device, a cryptography accelerator, and a communications device.

When creating the assembler, we were required to use generative AI. Due to the controversies surrounding LLM power and water usage, we focused on making prompts as efficient as possible to minimize our effect on the environment and the welfare of those who live around data centers. Additionally, from time to time, we decided to use open-source models such as DeepSeek to minimize our usage of frontier models whose data centers affect the communities around us.

Testing environments are also extremely important, as a good environment can decrease turnaround time when finding a bug. An improperly designed environment can hinder development and, at worst, leave bugs unidentified. We designed our testing environment to be as modular as possible, so that the only things needed when creating a new test are changing the input file (the instructions to run for the program) and the test description. In agile development or mission-critical projects, being able to easily create new tests without much setup ensures issues are caught as early as possible.

Power usage was a factor to consider when designing our actors. In real-world applications, minimizing power usage is important. Certain projects may have power constraints or temperature considerations. This project was not large enough for power consumption to be a factor taken into consideration for design, as the total on-chip power varied from $0.362$ to $0.386\text{ W}$. However, area utilization was a factor taken into account when designing, with Design 1 having $0.87\%$ and $0.73\%$ utilization for LUTs and registers, respectively. Design 2 had $0.64\%$ and $0.08\%$ utilization. The difference in utilization can help reduce fabrication costs if a user is constrained by their budget. The price to pay for integrating a smaller design into their system may be lower than for a larger one as less silicon is needed; however, this comes at the cost of speed.

Up to this point, the project followed something similar to a Waterfall approach, in which team members designed components upfront and sequentially, and then ran integration tests later. While that works for a small, synchronous team, it would almost definitely create bottlenecks when working on a global scale with asynchronous members. Minor mismatching errors (such as the assembler outputting hex instead of decimal) might not get caught until later on, costing days of back-and-forth communication across time zones. Switching to an Agile Scrum methodology could potentially solve this by breaking a larger project into short, iterative sprints (typically every 1–2 weeks), where the team delivers small, functionally tested pieces at the end of every sprint cycle. Tasks can be split/organized such that each backlog item gets its own git branch, and other teammates can review the pull requests when the local team is offline. Going a step further, the team can integrate Continuous Integration (CI) that would run all the steps we ran manually. CI would build the assembler and actors and run dxtest (or a different testbench). If any step fails, the entire pipeline would fail with very clear logs and graphics (GitLab and GitHub Actions possess those features). This would happen automatically each time the code is modified and pushed. Overseas teammates get immediate feedback without waiting for someone in another time zone to manually test their branch.

Alternate Designs

As previously mentioned, one alternative hardware design considered was Newton Form evaluation of polynomials. Newton's Form evaluation requires a set of nodes $\{t_{0}, \dots, t_{n}\}$ to build factors $(x - t_{i})$ which are used to evaluate the polynomial. These nodes are determined by interpolating some dataset. This proved to be beyond the scope of this project, so Newton Form evaluation was discarded. Had we decided to use it, the computation of polynomials itself is identical to Horner's method. However, the setup computations push the entire algorithm's time complexity to $O(n^{2})$, where $n$ is the number of coefficients. Additionally, extra hardware would be required to store the datasets and factors.

Another alternative hardware design considered was the implementation of the RAM module. Originally, from one of the previous labs, the RAM module was one vector with a length of 3 and a width of 10. Our PEA would require the RAM to be 16 bits wide and have 8 vectors of length 11 entries. One of our implementations combines eleven 16-bit entries into one 176-bit word that can be sliced to retrieve individual entries, leaving us with an 8-entry array with each entry being 176 bits wide. Our other implementation is an $8 \times 11$ 2D array with each entry being 16 bits, which contributes heavily to the area used by this design. Another design considered was a $1 \times 88$ 1D array with every eleven entries being a new coefficient vector. This was not chosen because of the limits of Verilog as a language. To load a coefficient vector into the PEA module, we would ideally like to load the entire vector at once. However, Verilog does not allow arrays to be inputs to modules. The workaround would be to concatenate the entries into one word and load the word with all entries at once instead of loading the entries one by one. This was much more time-efficient, reducing the number of cycles needed to compute the polynomial. This is the approach that the 2D array uses to connect with the PEA. This approach and the 8-entry vectors were the easiest to implement and understand, which is why they were selected.

For the PEA+, we implemented two additional features:

Change Coefficient Vector (CCV):

Usage: CCV A I x (where CCV is the instruction, A is the coefficient vector, I is the index in that vector, and x is the value to replace it with).

Benefit: Quickly tweak a vector and avoid unnecessary work. If a user wants to compute multiple different polynomials that share some values with each other, they can use this command instead of using STP each time.

Implementation Cost: Minimal. Changing one coefficient does not require its own CFDF. It can either be implemented using STP's CFDF or on its own inside the second-level FSM.

Scalar Multiplication (SMU):

Usage: SMU A s x (where SMU is the instruction, A is the coefficient vector, s is the scalar, and x is the value to evaluate with).

Benefit: Easily scale a polynomial. This is especially useful for computer graphics, such as adjusting curve weights in geometry shaders.

Implementation Cost: Minimal. Similar to CCV, SMU can be implemented on top of the EVP CFDF and multiply the result by the scalar $s$.

The two designs had slight differences in the implementation of CCV and SMU. For Design 1, CCV piggybacks off of the load STP states, since the actions are essentially the same, with the only difference being the number of coefficients changed. Design 2 handled the CCV command in FSM 2 itself. We did have to add a parameter for which coefficient index was being changed. SMU was even simpler, simply checking if the output was equal to the output of EVP * the scalar.

We also had different designs initially for how we handled $b$ inputs for the EVB instruction. We came up with two different designs:

Fired once per $x$ value, essentially mimicking running EVP $b$ times.

Reads all inputs inside a single firing, and loops through each evaluation after the inputs have been read.

This slight difference actually caused such a large difference in performance that it overcame the difference that resulted from Horner's vs. Estrin's. Each individual firing requires many different cycles that are not evaluation. So the first design, which fired $b$ times, ended up with extra overhead that negated its faster evaluation design. We ended up switching both designs to the second method of EVB, since leaving the designs as they were would mean Design 2 would largely dominate.

The last alternative design was within Design 1, which was implementing pipelining with Estrin's scheme. Estrin's scheme's parallel nature allows a new input to start evaluating after the previous input has finished its stage. This rapidly speeds up consecutive inputs, since you no longer have to wait for the previous evaluation to finish before starting the next. There is minimal extra resource usage with Estrin's, since these registers are already needed for the parallel computation. Verilog makes the implementation easier, as the <= non-blocking assignment runs on the posedge of a clock, so it will update every clock cycle. The differences between the two implementations can be seen in Figure 3.

With Pipelining:

Cycle

Load

S1

S2

S3

S4

OUT

1

A











2

B

A









3



B

A







4





B

A





5







B

A



6









B

A

7











B

Without Pipelining:

Cycle

Load

S1

S2

S3

S4

OUT

1

A











2



A









3





A







4







A





5









A



6











A

7

B











Figure 3: Evaluation With Pipelining Vs None

Technical Analysis

We learned a lot about LIDE-C and LIDE-V modules; a deep understanding of these design concepts was required to develop the PEA and PEA+. As mentioned previously, one improvement was made to the RAM module. By concatenating the entire vector into a single word, we were able to load the coefficient vector to the evaluation FSM at once, reducing the number of clock cycles needed if we were to load one entry at a time. Another improvement was in Design 1; some operations are done in one state instead of being spread across multiple states; this again reduced the number of cycles needed for the PEA. This can be measured by counting clock cycles till completion for the EVP and EVB commands. For the command EVB 1, 10, 8, Design 1 took 88 cycles vs. 116 in Design 2. From a complexity point of view, the two designs are equally complex, sharing the same CFDF and organization of FSMs. The only major difference is the method of evaluation.

While other hardware designs were discussed, we ultimately decided to implement the same one. The major differences between the designs were the third-level FSMs. Our system has 2 third-level FSMs: one for EVP & EVB and the other for STP. Alternate systems considered were a single FSM for all four commands and an individual FSM for each command. Each of these was discarded as both were more complex than our current design. A single FSM for each individual command fails to recognize that EVP and EVB can share a single CFDF, as their operations are similar. One FSM for all four overcomplicates the RST command, for which an entire CFDF is unnecessary.

Our implementation of RST is quite simple: first, we reset the module to a well-defined state, which for this system is a fifth mode we created. This is the FETCH mode that decodes the control buffer and selects which command to execute. By resetting to this state, the PEA is ready to consume the next input from the FIFOs. RST cannot interrupt a partially completed instruction, as it must wait for FETCH to decode it. The reset command does not wipe any coefficient vectors but rather invalidates them so they may not be used for any further computation. This was decided on as it is more efficient than wiping the RAM contents since they will be overwritten by STP at some point anyway.

Generative AI was used to create the initial structure and implementation of the assembler. We found that it was extremely useful for creating the initial skeleton of what we wanted, but struggled to apply changes correctly. From this, we learned that the use of AI can be majorly beneficial when starting out creating a project. It had cut down on design time for the opcodes, instructions, and core mechanics of the application. At some point, human intervention was needed. In our case, it was when updating the instruction layout. When generative AI was prompted to update the instruction format to a different bit amount, it both changed how it represented the instructions when printed in the values and how it outputted the instructions to a file (decided to split output into two separate files). Some of the example tests it provided were also incorrectly formatted. We found that taking these outputs and tweaking them ourselves saved us trouble from generative AI making further mishaps.

Design Validation

The largest architectural and logical difference between Design 1 and Design 2 stems from the differences in the method of polynomial evaluation. Horner's method in Design 2, as mentioned above, is optimized for a smaller area on a compact multiply-and-accumulate datapath. Design 1's Estrin's scheme, on the other hand, is optimized for evaluation speed as it parallelizes the multiplications and additions across a tree. There is, however, a case where Design 2 (Horner's) will be faster, which is at a low $N$. This is because Horner's will only need to compute up to that $N$ and exit. Estrin's, as implemented, will always complete the same number of calculations for any $N$. This, along with the necessary overhead, makes Horner's method faster at low values of $N$. Across our various testbenches, Design 2 has a critical path with the worst slack of $5.643\text{ ns}$ and Design 1 has $4.777\text{ ns}$. At $N = 4$, Design 2 executes EVP in $69.7\text{ ns}$ over 16 cycles while Design 1 executes in $75.9\text{ ns}$ over 15 cycles.

This made designing the testbench for performance difficult, as depending on the instruction, the results would be different. In the end, we decided it would be most fair to run a testbench that ran EVP for every $N$ and take the total time at the end. For EVB, we decided to test every $N$, with $b = 31$ to fairly represent the use case of EVB. These were longer workloads as well, which would more accurately display the differences in performance, since STP loads would impact the timing less.

We ran into a surprising result when running our tests initially. Our EVP tests ran within our expectations, with Design 1 being about 25% fewer cycles. The surprise came when running the EVB test, which resulted in Design 2 being about 20% faster. This result came from the difference in how we implemented EVB, which was discussed earlier in the Alternate Designs section. We decided to change both implementations of loading $b$ in EVB to be the same.

These changes did net reduce cycles, about 4.5% fewer cycles for the EVB test for Design 1, but again, the difference was not as apparent as we had expected. This prompted our final realization that Design 1 was not fully utilizing Estrin's parallel nature. This is further discussed in Alternate Designs.

After properly implementing Estrin's scheme, we ended up with these results:

X-axis: Resource usage, which was a combination of how many LUTs and registers (FFs) were used for each design, as those were the two most common for both designs.

Y-axis: Execution time ($\mu\text{s}$), calculated as clock cycles divided by the maximum frequency ($F_{\max}$). We calculated the number of cycles from the simulation runtime divided by the testbench clock, and found the frequency from the synthesis report under the timing summary.

Summary of Experimental Results (Figures 4, 5, and 6)

Figure 4 (Baseline PEA Only — Total Execution Time vs. Resource Usage):

D2 (PEA): ~920 LUTs+FFs | ~34.5 $\mu\text{s}$

D1 initial (PEA): ~2,750 LUTs+FFs | ~47.5 $\mu\text{s}$

D1 fixed b (PEA): ~2,740 LUTs+FFs | ~38.5 $\mu\text{s}$

D1 estrin's (PEA): ~2,930 LUTs+FFs | ~10.5 $\mu\text{s}$

Figure 5 (PEA+ Only — Total Execution Time vs. Resource Usage):

D2 (PEA+): ~940 LUTs+FFs | ~34.5 $\mu\text{s}$

D1 initial (PEA+): ~2,820 LUTs+FFs | ~49.5 $\mu\text{s}$

D1 fixed b (PEA+): ~2,815 LUTs+FFs | ~39.5 $\mu\text{s}$

D1 estrin's (PEA+): ~3,000 LUTs+FFs | ~11.0 $\mu\text{s}$

Looking at Figure 4 and Figure 5, it is clear that the Pareto designs are Design 2, using Horner's method, and Design 1, using Estrin's scheme and pipelining. There is a clear tradeoff between these two designs between resource usage and execution time. The execution times are combined from the EVP and EVB tests, so it does skew towards the results of EVB.

Figure 6 (Pareto Graphs for EVP and EVB Tests):

EVP (Scalar Execution Time): D2 executes in ~4.9 $\mu\text{s}$ (~920 LUTs+FFs), while D1 variants execute in ~4.2–4.3 $\mu\text{s}$ (~2,740–3,000 LUTs+FFs).

EVB (Stream Execution Time): D2 executes in ~29.5 $\mu\text{s}$ (~920 LUTs+FFs), D1 initial in ~43.5 $\mu\text{s}$, D1 fixed $b$ in ~33.5 $\mu\text{s}$, and D1 Estrin's with pipelining in ~6.2 $\mu\text{s}$ (~2,930–3,000 LUTs+FFs).

Looking at Figure 6, we can see the differences each design choice made relative to the performance of either test. The different designs within Design 1 were targeted towards fixing EVB, so it makes sense that the EVP test remains mostly unchanged. The two other designs remain non-dominated for the EVP test, as they use fewer resources at the cost of some performance. This is not the case for EVB, where they are clearly dominated by either Horner's method or Estrin's scheme with pipelining. Comparing the Pareto designs to each other: for PEA, Design 2 uses ~68% fewer resources compared to Design 1. However, Design 1 is 380% faster for EVB and 21% faster for EVP.

Regarding our instructions for PEA+, these were not a focus while comparing performance. Neither instruction, CCV or SMU, changes the architecture of how polynomials are evaluated. In both designs, both instructions are designed in similar manners. Any meaningful differences found in a test comparing the two designs would be overshadowed by the differences from the evaluation instructions, not from the PEA+ additions.

Testing Plans

We organized our testing environment by having a tree of directories. At the top level are directories of the main areas of development: assembler, Verilog, and C implementations. Within these are subdirectories based on design type, PEA versus PEA+, and test types.

team3/
└── test/
    ├── test_assembler/
    ├── test_c/
    │   ├── test_pea/
    │   └── test_pea_plus/
    └── test_verilog/
        ├── test_pea/
        │   ├── design_1/
        │   └── design_2/
        └── test_pea_plus/
            ├── design_1/
            └── design_2/


Figure 7: Test Directory

Each test suite is built around the dxtest framework, and makeme builds. When dxtest executes the test's runme script, it calls the assembler to generate the required inputs, which were formatted as hexadecimal for LIDE-V and decimal for LIDE-C. The testbench then runs the actors and compares the standard output and standard error against the anticipated output. This allowed us to quickly verify changes to the assembler, LIDE-C actor, and LIDE-V modules.

We had multiple baseline tests to confirm that STP, EVP, and EVB accurately stored polynomials, computed single/batch evaluations, and had a 1:1 ratio between output and error tokens. To verify boundary conditions, we tested maximum polynomial degree ($N = 10$), batch sizes, and signed 16-bit/multiple digit values across the interface. Error handling and reset behavior were verified through negative tests to ensure that uninitialized or out-of-bounds evaluations resulted in a 0 output with an error status of 1. For the PEA+, we ensured that all the PEA tests worked, as well as additional tests that verified the two new features.

We also had a dedicated test suite for the assembler. Although in all tests (both LIDE-C and LIDE-V) the assembler is tested, we wanted an environment to test it in isolation in case bugs arise, so we could narrow down what component it came from. The assembler uses the LIDE test environment, with each test having a runme and a makeme file. The makeme file runs gcc to compile the assembly code and the test suite driver, while the runme runs the compiled executable. To ensure that all PEA instructions were tokenized correctly, we created different combinations of the instructions to ensure it was tokenizing values correctly.

Conclusions

Before designing our PEA, our first step was to understand the framework we would be using. The team studied the LIDE-C and LIDE-V design methodologies first, ensuring we understood what each component was for. Highly detailed diagrams and CFDFs were drawn out to map connections between modules. After a complete understanding of the LIDE framework was obtained, we started designing the PEA around it. Our main design methodology was to design according to the LIDE structure, following the same core function data flow.

Our key creative approaches were in implementing the instructions STP, EVP, EVB, RST, and the PEA+ instructions CCV and SMU. Here we wanted to capitalize on the fact that some instructions share the same core computation, which means that they should also share the same core functional data flow. This led to two separate third-level finite state machines being created, one for each distinct CFDF.

The potential impact of this project is that it can be used for functions that require fast evaluations of polynomials, such as signal processing, where FIR filters use polynomial computations; communications such as CRC and other such error-checking methodologies; graphics; cryptography; machine learning; and more. Above all else, though, the main impact of this project is the educational value this experience provided us as students. We were able to explore different designs of the same module and compare the design trade-offs with the performance results. The PEA is a fairly complex module, and testing and verifying were a very useful experience. Additionally, working under a well-defined design specification while still allowing for creative design was an extremely impactful aspect of this project.

One challenge faced was the design environment. Most of the team was unfamiliar with Vim. However, this provided us with a valuable lesson as we were able to learn more about a new technology commonly used in industry. The LIDE structure was another challenge that we faced. This structure was just as unfamiliar as Vim. While the earlier labs provided some basic experience, designing a complex module using this design was a challenge that was simply solved by studying the code. This proved to be extremely valuable moving forward into the later stages of the project, as a fundamental understanding of the structure of the code allowed us to efficiently build on top of it for the PEA+.

Overall, this project was a highly valuable learning experience, giving us an understanding of designing within a given framework, exploring design methodologies, analyzing performance, implementation tradeoffs, and working as a team.