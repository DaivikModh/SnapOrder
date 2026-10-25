const express = require("express");
const cors = require("cors");
const multer = require("multer");
const app = express();
const UserRouter = require("./routes/user")
require("dotenv").config();
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

const db = require("./config/db");

const PORT = process.env.PORT;

const storage = multer.diskStorage({
  destination: (req, file, cb) => {
    cb(null, "uploads/");
  },
  filename: (req, file, cb) => {
    cb(null, `${Date.now}-${file.originalname}`);
  },
});
const upload = multer({ storage: storage });

// Routes
app.use("/api/user",UserRouter);

app.listen(PORT, function () {
  console.log("Backend is live at port: 3000");
});
