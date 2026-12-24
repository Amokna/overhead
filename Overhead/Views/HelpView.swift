import SwiftUI

/// The instruction manual, coloured like the display it explains.
struct HelpView: View {
    let close: () -> Void

    var body: some View {
        let p = Theme.palette
        PageView("HOW TO READ THIS", close: close) {
            VStack(alignment: .leading, spacing: 10) {
                Group {
                    Paragraph("THE APP PICKS THE AIRCRAFT NEAREST TO YOU AND TAKES TURNS WHEN THERE ARE SEVERAL. TAP ANY AIRCRAFT ON THE MAP TO SEE THAT ONE FOR A MINUTE.")
                    heading("THE DETAILS")
                    item("ACA103", p.primary, "THE CALLSIGN, USED ON THE RADIO. ACA IS THE AIRLINE (AIR CANADA), 103 THE FLIGHT.")
                    item("B789", p.aircraftType, "THE AIRCRAFT TYPE. TAP IT, OR THE PHOTO, TO READ ABOUT THAT MODEL.")
                    item("C-FVND", p.registration, "THE REGISTRATION, LIKE A LICENCE PLATE. C- IS CANADA, N IS THE UNITED STATES.")
                    item("YYZ → YVR", p.route, "FROM AND TO, AS AIRPORT CODES. ROUTE UNKNOWN MEANS NONE IS PUBLISHED, AS WITH MOST PRIVATE, CARGO AND MILITARY FLIGHTS.")
                }
                Group {
                    item("12,500 FT", p.primary, "HEIGHT ABOVE SEA LEVEL. BELOW IT: ↑ CLIMBING OR ↓ DESCENDING, IN FEET PER MINUTE.")
                    item("240 KT", p.primary, "SPEED OVER THE GROUND. 1 KNOT IS 1.85 KM/H. BELOW IT: HOW FAR AWAY, AND WHICH WAY TO LOOK.")
                    heading("FLIGHT PHASE")
                    Paragraph("AN ESTIMATE FROM HEIGHT, SPEED AND CLIMB.")
                    item("TAKEOFF, CLIMBING", p.green, "GOING UP")
                    item("CRUISING", p.aircraftType, "LEVEL")
                    item("DESCENDING, APPROACHING", p.amber, "COMING DOWN")
                    item("LANDING", p.orange, "ABOUT TO TOUCH DOWN")
                }
                Group {
                    heading("THE RADAR")
                    item("+ AND -", p.primary, "ZOOM IN AND OUT, FROM 5 TO 100 KM. PINCHING THE MAP DOES THE SAME.")
                    item("WHITE CROSS", p.registration, "YOU, ALWAYS IN THE MIDDLE. NORTH IS UP.")
                    item("YELLOW RING", p.primary, "INSIDE IT COUNTS AS OVERHEAD. OTHER RINGS SHOW DISTANCE IN KM.")
                    item("YELLOW AIRCRAFT", p.primary, "THE ONE IN THE DETAILS. ITS NOSE SHOWS WHERE IT IS GOING.")
                    item("OUTLINED AIRCRAFT", p.aircraftType, "ITS POSITION IS OLD.")
                }
                Group {
                    heading("TOP AND BOTTOM")
                    item("LIVE", p.live, "DATA IS ARRIVING. LATE OR NO LINK MEANS IT ISN'T, AND THE APP KEEPS TRYING.")
                    item("AC 2/9", p.secondary, "THIS IS THE 2ND NEAREST OF 9 AIRCRAFT ON THE RADAR.")
                    item("NEXT 12S", p.secondary, "TIME UNTIL THE NEXT UPDATE. UPD IS THE LAST ONE.")
                    item("SCANNING AIRSPACE", p.live, "NOTHING IS OVERHEAD, SO YOU GET A CLOCK. TO SEE MORE, RAISE \"COUNTS AS OVERHEAD\" IN THE MENU.")
                    Paragraph("NOT FOR NAVIGATION.", colour: p.secondary)
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Line(text, Theme.sizes.medium, Theme.palette.primary, height: 30)
            Rule()
        }
    }

    private func item(_ sample: String, _ colour: UInt32, _ meaning: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Paragraph(sample, colour: colour)
            Paragraph(meaning)
        }
    }
}
