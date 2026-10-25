const db = require("../config/db");
const jwt = require("jsonwebtoken");
const bcrypt = require("bcrypt");

const User = {
  getAllUser: async () => {
    const q = `Select * from users Order BY ASC`;
    const { rows } = await db.query(q);
    return rows;
  },
  createNewUser: async (username, email, password,role) => {
    const hashPassword = await bcrypt.hash(password,10);
    const q = `Insert into users (username,email,password,role) VALUES ($1,$2,$3,$4) RETURNING *`;
    const { rows } = await db.query(q, [username, email, hashPassword,role]);
    return rows[0];
  },
  getOneUser: async (id) => {
    const q = `Select * from users where id = $1`;
    const { rows } = await db.query(q, [id]);
    return rows[0];
  },
  checkCerdentials:async (email,password) => {
    const hashPassword = await bcrypt.hash(password,10);
    const q = `Select * from users where email = $1 and password = $2`;
    const { rows } = await db.query(q, [email, hashPassword]);
    if(rows!==0) {
      const token = jwt.sign({
        id:rows[0].id,
        role:rows[0].role,
      },process.env.JWT_SECRET)
      return {data :rows[0],token:token};
    } else {
      return false;
    }
  },
  updateOneUser: async (id, name, email, password) => {},
};

module.exports = User;
