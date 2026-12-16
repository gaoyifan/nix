BEGIN {
    print "# HELP sas_non_medium_errors_total Non-medium errors reported by the disk."
    print "# TYPE sas_non_medium_errors_total counter"
    print "# HELP sas_invalid_dwords_total Invalid DWORDs received by the PHY."
    print "# TYPE sas_invalid_dwords_total counter"
    print "# HELP sas_running_disparity_errors_total Running disparity errors on the PHY."
    print "# TYPE sas_running_disparity_errors_total counter"
    print "# HELP sas_dword_sync_losses_total Losses of DWORD synchronization on the PHY."
    print "# TYPE sas_dword_sync_losses_total counter"
    print "# HELP sas_phy_reset_problems_total PHY reset problems."
    print "# TYPE sas_phy_reset_problems_total counter"
}

/^device / { device = $2 }
/Non-medium error count:/ { print "sas_non_medium_errors_total{device=\"" device "\"}", $NF }
/relative target port id =/ { port = $NF }
/phy identifier =/ && !/attached/ {
    labels = "{device=\"" device "\",port=\"" port "\",phy=\"" $NF "\"}"
}
/Invalid DWORD count =/                 { print "sas_invalid_dwords_total" labels, $NF }
/Running disparity error count =/       { print "sas_running_disparity_errors_total" labels, $NF }
/Loss of DWORD synchronization count =/ { print "sas_dword_sync_losses_total" labels, $NF }
/Phy reset problem count =/             { print "sas_phy_reset_problems_total" labels, $NF }
