# fleet.sh — fleet's shell integration, in either shell: its completion (anfs/core's
# anfs_complete asks `fleet __complete`, so nothing here goes stale), and with it `fleet cd`
# (core's: to where `fleet path` says)

anfs_complete fleet
