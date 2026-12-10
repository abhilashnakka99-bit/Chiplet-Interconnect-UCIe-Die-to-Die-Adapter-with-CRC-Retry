// =============================================================================
// ucie_tb_pkg.sv  --  all UVM testbench classes in one package
// =============================================================================
package ucie_tb_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import ucie_pkg::*;

  `include "ucie_items.svh"
  `include "ucie_fdi_agent.svh"
  `include "ucie_link_monitor.svh"
  `include "ucie_scoreboard.svh"
  `include "ucie_coverage.svh"
  `include "ucie_env.svh"
  `include "ucie_seqs.svh"
  `include "ucie_base_test.svh"
  `include "ucie_tests.svh"
endpackage
