const User = require("../models/user");

const UserController = {
  getUsers: async (req, res) => {
    try {
      const data = await User.getAllUser();
      res.json({ data: data });
    } catch (error) {
      console.error(err);
      res.status(500).json({ success: false, message: "Server Error" });
    }
  },
   register: async (req, res) => {
    try{
      const data = req.body;
      const username = data.username;
      const email = data.email;
      const password = data.password;
      const role = "staff";
      const output = await User.createNewUser(username, email, password, role);
      res.json({ data: output });
    }
    catch(err){
      res.json({message:"ERROR", error:err})
    }
  },
  login:async (req,res) =>{
    try {
      const data = req.body;
      const email = data.email;
      const password = data.password;

      const output = await User.checkCerdentials(email,password);
      if(output){
        res.json({message:"Login Sucessfully", data: output.data,token:output.token});
      } else {
        res.json({message:"Invalid Cerdentials"});
      }
    } catch (error) {
      console.error(error);
      res.status(500).json({ success: false, message: "Server Error" });
    }
  }
};

module.exports = UserController;