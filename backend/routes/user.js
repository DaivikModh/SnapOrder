const express = require("express");
const UserRouter = express.Router();
const {register,getUsers,login} = require("../controllers/userController");

UserRouter.post("/register", register); 
UserRouter.post("/login", login); 
module.exports = UserRouter;
