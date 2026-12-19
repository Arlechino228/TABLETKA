.pragma library

// All silhouettes share a 32 × 24 view box. The pose describes the character's
// idle rhythm, audio response and accessory placement within that view box.
const profiles = {
    robot: {
        name: "Robot", color: "#b9d1e6", ink: "#20374c", detail: "#7bb5db",
        body: "M5 8Q5 5 9 5H23Q27 5 27 9V18Q27 22 23 22H9Q5 22 5 18Z M15 5V2H17V5Z M14 1A2 2 0 1 1 18 1A2 2 0 1 1 14 1",
        trim: "M8 9Q8 8 10 8H22Q24 8 24 10V16Q24 18 22 18H10Q8 18 8 16Z",
        gaze: [16,13,9], idle: [1800,0.5,4], beat: [0.8,12,0.12], outfit: [16,11,0.90]
    },
    slime: {
        name: "Slime", color: "#82d981", ink: "#174e40", detail: "#afefb1",
        body: "M3 17C3 13 7 11 8 7C9 4 14 2 19 5C24 7 24 11 27 13C33 18 29 23 24 23H9C4 23 2 20 3 17Z",
        trim: "M7 16Q11 12 13 8Q16 6 18 8Q13 11 12 16Q10 19 7 16Z",
        gaze: [17,15,8], idle: [2200,1.3,1], beat: [0.3,1,0.28], outfit: [16,12,0.93]
    },
    ghost: {
        name: "Ghost", color: "#e7e1fb", ink: "#44385e", detail: "#b9addd",
        body: "M5 21V12C5 6 10 2 16 2S27 6 27 12V21Q25 23 22 20Q20 18 18 21Q16 24 13 21Q11 18 9 21Q7 24 5 21Z",
        trim: "M6 17Q9 20 13 17Q17 22 22 17Q25 20 27 17V21Q25 23 22 20Q20 18 18 21Q16 24 13 21Q11 18 9 21Q7 24 6 21Z",
        gaze: [16,12,8], idle: [2950,2.4,5], beat: [2.4,7,0.08], outfit: [16,10,0.90]
    },
    cat: {
        name: "Cat", color: "#edcfa9", ink: "#52301f", detail: "#d38e87",
        body: "M5 16V4Q6 1 8 4L12 8Q16 7 20 8L24 4Q27 2 27 5V16Q27 22 21 22H11Q5 22 5 16Z",
        trim: "M7 5L11 9H7Z M25 5L21 9H25Z M14 17Q16 16 18 17L16 19Z",
        gaze: [16,14,9], idle: [2600,0.75,8], beat: [1.7,-9,0.10], outfit: [16,11,0.86]
    },
    rabbit: {
        name: "Rabbit", color: "#eee4df", ink: "#594658", detail: "#efa4b7",
        body: "M7 11C5 7 5 0 8 0C11 0 13 4 13 9H19C19 4 21 0 24 0C27 1 26 8 25 11Q29 14 27 19Q25 23 16 23Q7 23 5 18Q4 14 7 11Z",
        trim: "M8 2Q10 2 11 9L9 10Q7 6 8 2Z M24 2Q25 5 23 10L21 9Q22 2 24 2Z M14 18Q16 16 18 18L16 20Z",
        gaze: [16,15,9], idle: [1540,1.8,3], beat: [3.7,3,0.16], outfit: [16,12,0.87]
    },
    cactus: {
        name: "Cactus", color: "#6ac391", ink: "#21493d", detail: "#f4ab98",
        body: "M11 18V7Q11 2 16 2Q21 2 21 7V14H23V10Q23 7 26 7Q28 7 28 10V15Q28 20 23 20H21V23H11V17H8Q4 17 4 13V9Q4 7 6 7Q9 7 9 10V13H11Z",
        trim: "M10 19H22L20 24H12Z M15 3L13 1L16 1L18 0L19 2L17 4Z",
        gaze: [16,11,5], idle: [3450,0.4,8], beat: [0.7,-15,0.04], outfit: [16,10,0.73]
    },
    alien: {
        name: "Alien", color: "#b3e590", ink: "#1d3844", detail: "#81ca74",
        body: "M16 2C24 2 29 6 28 12C27 16 21 23 16 23S5 16 4 12C3 6 8 2 16 2Z",
        trim: "M9 6Q16 1 23 6Q16 4 9 6Z M13 18Q16 20 19 18Q16 22 13 18Z",
        gaze: [16,12,10], idle: [1850,1.9,6], beat: [1.8,14,0.12], outfit: [16,11,0.87]
    },
    chick: {
        name: "Chick", color: "#ffda77", ink: "#523226", detail: "#f18f50",
        body: "M16 4Q17 0 22 1L20 5Q28 8 28 15Q28 22 20 22H12Q3 22 3 16Q3 10 10 8Q11 4 16 4Z",
        trim: "M18 14L27 17L18 19Z M9 22H13V24H6Z M17 22H21L24 24H17Z",
        gaze: [17,12,8], idle: [1330,1.0,6], beat: [3.1,-13,0.19], outfit: [15,11,0.85]
    },
    cloud: {
        name: "Cloud", color: "#d8efff", ink: "#3d6186", detail: "#9bd0f5",
        body: "M6 21C0 21 0 13 5 11Q5 6 11 6Q14 1 20 3Q25 4 26 10C34 10 34 21 27 21Z",
        trim: "M3 18Q7 20 11 17Q16 21 21 17Q27 20 31 16Q31 21 26 21H7Q4 21 3 18Z",
        gaze: [16,14,9], idle: [3700,1.8,4], beat: [1.1,10,0.15], outfit: [17,10,0.84]
    },
    octopus: {
        name: "Octopus", color: "#da9ce3", ink: "#483158", detail: "#f2c4ed",
        body: "M6 16V11Q6 3 16 3Q26 3 26 11V16Q27 20 31 17Q32 21 28 22Q25 23 22 20Q23 24 19 24Q17 24 16 21Q14 24 11 24Q8 23 9 20Q5 24 2 21Q0 20 1 17Q4 20 6 16Z",
        trim: "M8 15A2 1 0 1 0 12 15A2 1 0 1 0 8 15M20 15A2 1 0 1 0 24 15A2 1 0 1 0 20 15",
        gaze: [16,12,9], idle: [2140,1.0,7], beat: [1.5,-11,0.23], outfit: [16,11,0.87]
    },
    camera: {
        name: "Video Camera", color: "#adc3dc", ink: "#203950", detail: "#6b88ad",
        body: "M3 7Q3 4 6 4H20Q24 4 24 8V10L30 6V21L24 17V18Q24 21 20 21H6Q3 21 3 18Z",
        trim: "M5 7H9V9H5Z M25 11L28 9V18L25 16Z M5 18H9V19H5Z",
        gaze: [13,13,0], lens: 9, idle: [3050,0.55,5], beat: [0.85,-7,0.12], outfit: [13,11,0.84]
    },
    tv: {
        name: "Retro TV", color: "#dcb892", ink: "#254757", detail: "#8dc1bf",
        body: "M3 8Q3 5 6 5H14L10 1H12L16 5L21 0H23L19 5H26Q29 5 29 9V18Q29 22 26 22H6Q3 22 3 18Z",
        trim: "M6 11Q6 8 9 8H20Q23 8 23 11V17Q23 19 20 19H9Q6 19 6 17Z M25 10H27V13H25Z M25 15H27V16H25Z",
        gaze: [14,13,8], idle: [2460,0.45,3], beat: [0.6,17,0.09], outfit: [15,11,0.88]
    },
    astronaut: {
        name: "Astronaut", color: "#e1e9f4", ink: "#ecfbff", detail: "#5c86a5",
        body: "M7 18Q3 15 3 11Q3 2 16 2Q29 2 29 11Q29 15 25 18L23 22H9Z M3 9H1V16H4 M29 9H31V16H28",
        trim: "M7 11Q7 6 16 6Q25 6 25 11V13Q25 18 16 18Q7 18 7 13Z",
        gaze: [16,12,8], idle: [3380,2.1,6], beat: [2.9,-6,0.04], outfit: [16,11,0.98]
    },
    digitalEye: {
        name: "Digital Eye", color: "#7a91af", ink: "#c5f8ff", detail: "#304669",
        body: "M1 12Q7 3 16 3Q25 3 31 12Q25 21 16 21Q7 21 1 12Z",
        trim: "M4 12Q9 7 16 7Q23 7 28 12Q23 17 16 17Q9 17 4 12Z M14 1H18V3H14Z M14 21H18V23H14Z",
        gaze: [16,12,0], lens: 7, idle: [1700,1.1,10], beat: [1.4,18,0.18], outfit: [16,11,0.80]
    },
    flower: {
        name: "Flower", color: "#e7b5dc", ink: "#694237", detail: "#f1d793",
        body: "M15 17V23H17V17Q13 15 10 20L15 21V17 M17 21Q20 17 24 18Q22 22 17 23Z M11 7C6 3 12 0 16 4C18 -1 24 1 22 7C29 8 26 14 22 14C22 20 16 19 15 16C11 20 6 16 10 12C4 13 5 6 11 7Z",
        trim: "M11 10A5 5 0 1 0 21 10A5 5 0 1 0 11 10Z",
        gaze: [16,10,5], idle: [2750,0.5,11], beat: [0.8,20,0.10], outfit: [16,9,0.78]
    },
    bear: {
        name: "Bear", color: "#c99368", ink: "#4b2d26", detail: "#edc79e",
        body: "M7 10C1 8 3 1 8 2Q13 2 13 6H19Q19 2 24 2C29 2 31 8 25 10C30 17 24 23 16 23S2 17 7 10Z",
        trim: "M11 16Q11 13 16 13Q21 13 21 16Q21 20 16 20Q11 20 11 16Z M6 6Q8 3 10 7Z M22 7Q24 3 26 6Z",
        gaze: [16,12,10], idle: [3120,0.75,5], beat: [1.6,5,0.13], outfit: [16,11,0.91]
    },
    fox: {
        name: "Fox", color: "#f19a62", ink: "#512b2d", detail: "#fff1d7",
        body: "M4 3L12 7Q16 5 20 7L28 3L27 15L22 20Q16 24 10 20L5 15Z",
        trim: "M6 14Q13 12 16 19Q19 12 26 14L22 20Q16 24 10 20Z M6 6L10 9L7 12Z M26 6L22 9L25 12Z",
        gaze: [16,12,10], idle: [1980,1.2,9], beat: [2.6,-17,0.09], outfit: [16,11,0.83]
    },
    nova: {
        name: "Nova", color: "#ffe285", ink: "#5c3351", detail: "#f89955",
        body: "M16 0L21 7L31 9L24 15L26 24L16 20L6 24L8 15L1 9L11 7Z",
        trim: "M2 9L11 8L8 12Z M30 9L21 8L24 12Z M13 17Q16 20 19 17Q16 22 13 17",
        gaze: [16,13,8], idle: [1850,1.2,12], beat: [2,16,.16], outfit: [16,11,.8]
    },
    axolotl: {
        name: "Axolotl", color: "#ffb9d8", ink: "#622957", detail: "#ff648f",
        body: "M5 14Q5 5 16 5Q27 5 27 14Q27 22 16 22Q5 22 5 14",
        trim: "M7 10Q0 9 2 3L8 8M6 15Q0 16 0 11L6 12M7 18Q2 23 1 18L6 16M25 10Q32 9 30 3L24 8M26 15Q32 16 32 11L26 12M25 18Q30 23 31 18L26 16M13 17Q16 19 19 17Q16 21 13 17",
        gaze: [16,13,10], idle: [2150,1.45,6], beat: [1.2,-8,.16], outfit: [16,11,.86]
    },
    comet: {
        name: "Comet", color: "#8ce7ff", ink: "#213461", detail: "#b493ff",
        body: "M1 0L17 4C32 2 35 23 20 23Q10 23 7 15L0 8L8 9Z",
        trim: "M1 0L13 6L10 8ZM2 10L9 11L10 16ZM15 6Q22 2 26 9Q21 6 15 6",
        gaze: [20,14,8], idle: [1380,1.6,-8], beat: [2,11,.12], outfit: [20,11,.8]
    },
    sprout: {
        name: "Sprout", color: "#bdef9b", ink: "#224d3b", detail: "#3bc589",
        body: "M6 16C6 6 26 6 26 16C26 26 6 26 6 16",
        trim: "M15 10V7Q5 8 6 1Q15 0 16 6Q18 0 27 1Q26 8 17 7V10Z",
        gaze: [16,16,8], idle: [2400,.9,10], beat: [1,-16,.18], outfit: [16,13,.76]
    },
    penguin: {
        name: "Penguin", color: "#7484bd", ink: "#283050", detail: "#e6f6ff",
        body: "M6 12Q6 1 16 1Q26 1 26 12L31 20L25 18Q25 24 16 24Q7 24 7 18L1 20Z",
        trim: "M8 13Q8 5 16 9Q24 5 24 13V17Q24 22 16 22Q8 22 8 17Z",
        gaze: [16,13,8], idle: [1680,.8,9], beat: [2,15,.08], outfit: [16,10,.86]
    },
    jelly: {
        name: "Jelly", color: "#baaaff", ink: "#37214f", detail: "#80e7ff",
        body: "M3 15C3 -3 29 -3 29 15Q16 19 3 15",
        trim: "M6 15Q4 20 8 23L10 22Q7 19 9 16M13 16Q16 20 13 23H17Q20 19 17 16M22 16Q19 20 24 23L26 21Q23 19 25 15M10 7Q12 3 17 5Z",
        gaze: [16,11,9], idle: [3100,2,4], beat: [2.6,7,.17], outfit: [16,9,.85]
    },
    rocket: {
        name: "Rocket", color: "#dbe6f5", ink: "#91e5ff", detail: "#e77e83",
        body: "M16 0Q24 7 22 16L27 22L20 20H12L5 22L10 16Q8 7 16 0Z",
        trim: "M16 0Q19 3 20 6H12Q13 3 16 0Z M10 15L5 22L12 20Z M22 15L27 22L20 20Z M13 21H19L16 24Z",
        gaze: [16,12,0], lens: 7, idle: [1460,1.65,7], beat: [4,11,0.06], outfit: [16,10,0.73]
    }
}

const gallery = [{ key: "eyes", name: "Eyes" }].concat(Object.keys(profiles).map(key => ({
    key: key, name: profiles[key].name
})))
